import std/[os, osproc, strutils, unittest]

when defined(windows):
  const exeExt = ".exe"
else:
  const exeExt = ""

let repoRoot = getCurrentDir()
let writeBin = repoRoot / "bin" / ("nwn_nwsync_write" & exeExt)
let printBin = repoRoot / "bin" / ("nwn_nwsync_print" & exeExt)

proc runCmd(cmd: string): tuple[output: string, exitCode: int] =
  let res = execCmdEx(cmd)
  (output: res.output, exitCode: res.exitCode)

proc createFixtureDir(baseDir: string): string =
  let srcDir = baseDir / "src_files"
  createDir(srcDir)
  # Minimal placeholder files for script bytecode, source code, and debug info
  writeFile(srcDir / "test_script.ncs", "NCS_DUMMY_BYTECODE")
  writeFile(srcDir / "test_script.nss", "// void main() {}")
  writeFile(srcDir / "test_script.ndb", "NDB_DUMMY_DEBUG")
  result = srcDir

proc extractManifestHash(writeOutput: string): string =
  for line in writeOutput.splitLines():
    let parts = line.strip().splitWhitespace()
    if parts.len > 0:
      let candidate = parts[^1].strip(chars = {'"', ','})
      if candidate.len == 40 and candidate.allCharsInSet(HexDigits):
        return candidate
  raise newException(ValueError, "No manifest SHA1 found in the output:\n" & writeOutput)

suite "nwsync --include-nss und --include-ndb":
  setup:
    let workDir = getTempDir() / ("nwsync_test_" & $getCurrentProcessId())
    removeDir(workDir)
    createDir(workDir)
    let srcDir = createFixtureDir(workDir)

  teardown:
    removeDir(workDir)

  test "Standard run excludes .nss and .ndb":
    let syncRepo = workDir / "repo_default"
    createDir(syncRepo)

    let w = runCmd(quoteShell(writeBin) & " " & quoteShell(syncRepo) & " " & quoteShell(srcDir))
    check w.exitCode == 0

    let manifestHash = extractManifestHash(w.output)
    let manifestPath = syncRepo / "manifests" / manifestHash
    check fileExists(manifestPath)

    let p = runCmd(quoteShell(printBin) & " " & quoteShell(manifestPath))
    check p.exitCode == 0
    check "ncs test_script" in p.output
    check "nss test_script" notin p.output
    check "ndb test_script" notin p.output

  test "--include-nss includes only .nss files":
    let syncRepo = workDir / "repo_nss"
    createDir(syncRepo)

    let w = runCmd(
      quoteShell(writeBin) & " --include-nss " &
      quoteShell(syncRepo) & " " & quoteShell(srcDir)
    )
    check w.exitCode == 0

    let manifestHash = extractManifestHash(w.output)
    let manifestPath = syncRepo / "manifests" / manifestHash
    let p = runCmd(quoteShell(printBin) & " " & quoteShell(manifestPath))
    check p.exitCode == 0
    check "ncs test_script" in p.output
    check "nss test_script" in p.output
    check "ndb test_script" notin p.output

  test "--include-ndb and combined flags work":
    let syncRepo = workDir / "repo_both"
    createDir(syncRepo)

    let w = runCmd(
      quoteShell(writeBin) & " --include-nss --include-ndb " &
      quoteShell(syncRepo) & " " & quoteShell(srcDir)
    )
    check w.exitCode == 0

    let manifestHash = extractManifestHash(w.output)
    let manifestPath = syncRepo / "manifests" / manifestHash
    let p = runCmd(quoteShell(printBin) & " " & quoteShell(manifestPath))
    check p.exitCode == 0
    check "ncs test_script" in p.output
    check "nss test_script" in p.output
    check "ndb test_script" in p.output