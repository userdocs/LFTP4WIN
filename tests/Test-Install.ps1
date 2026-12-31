#Requires -Version 5.1
<#
.SYNOPSIS
  Runs LFTP4WIN-installer.cmd into an empty folder and checks the result.

.DESCRIPTION
  Does a real install (Cygwin plus the LFTP4WIN-CORE skeleton), runs the first
  start step the launchers run, and checks that what the installer and the
  skeleton expect from each other is in place. It also fails when anything
  outside the install folder changed: the registry, environment variables,
  scheduled tasks, shortcuts or known files in the user's profile. Outside.ps1
  says exactly what is watched. The registry values the install did write are
  taken back at the end.

  The GitHub Actions workflow in both LFTP4WIN and LFTP4WIN-CORE runs this
  script. It can also be run by hand on Windows. It needs git on PATH when
  -CorePath is used, and internet access to download Cygwin.

.PARAMETER InstallerPath
  The installer to test. Defaults to the one in this repository.

.PARAMETER CorePath
  A local LFTP4WIN-CORE checkout to install instead of GitHub master. Tracked
  files are taken as they are on disk, committed or not. A new file is only
  included once it has been added with "git add".

.PARAMETER CoreUrl
  A zip archive URL to install instead of GitHub master, for example
  https://github.com/userdocs/LFTP4WIN-CORE/archive/some-branch.zip

.PARAMETER InstallDir
  An empty or missing folder to install into. Defaults to a new temp folder.
  Avoid spaces in the path.

.PARAMETER Keep
  Keep the install folder when every check passes. It is always kept when a
  check fails, so it can be inspected.

.PARAMETER LockTimeoutMinutes
  Only one install test runs on a machine at a time. If another is running,
  wait this long for it to finish, then exit with code 3. Use 0 to not wait.

.EXAMPLE
  .\tests\Test-Install.ps1 -CorePath ..\LFTP4WIN-CORE
#>
[CmdletBinding()]
param(
  [string]$InstallerPath = (Join-Path $PSScriptRoot '..\LFTP4WIN-installer.cmd'),
  [string]$CorePath,
  [string]$CoreUrl,
  [string]$InstallDir,
  [switch]$Keep,
  [int]$LockTimeoutMinutes = 60
)

$ErrorActionPreference = 'Stop'

if ($CorePath -and $CoreUrl) { throw 'Use -CorePath or -CoreUrl, not both.' }

. (Join-Path $PSScriptRoot 'Outside.ps1')

$InstallerPath = (Resolve-Path -LiteralPath $InstallerPath).Path
$tempRoot = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }
$runId = [Guid]::NewGuid().ToString('N').Substring(0, 8)

# ---------------------------------------------------------------------------
# One install test at a time on this machine
# ---------------------------------------------------------------------------
# The lock is a file held open for this script alone. Windows lets go of it
# when the script ends, however it ends. tests/Test-Lock.ps1 uses the same path.
$lockPath = Join-Path ([IO.Path]::GetTempPath()) 'lftp4win-install-test.lock'
$lock = $null
$lockDeadline = [DateTime]::UtcNow.AddMinutes($LockTimeoutMinutes)
$saidWaiting = $false
while (-not $lock) {
  try {
    $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
  } catch [IO.IOException] {
    if ([DateTime]::UtcNow -ge $lockDeadline) {
      Write-Host "Another install test is running, and it did not finish within $LockTimeoutMinutes minutes. Nothing was installed."
      exit 3
    }
    if (-not $saidWaiting) {
      Write-Host 'Another install test is running. Waiting for it to finish...'
      $saidWaiting = $true
    }
    Start-Sleep -Seconds 5
  }
}

# Set before anything can fail, because the clean-up at the end reads them.
$outsideBefore = $null
$installRoots = @()

try {
  if (-not $InstallDir) { $InstallDir = Join-Path $tempRoot "lftp4win-test-$runId" }
  if (Test-Path -LiteralPath $InstallDir) {
    if (Get-ChildItem -LiteralPath $InstallDir -Force | Select-Object -First 1) {
      throw "Install folder is not empty: $InstallDir"
    }
  } else {
    New-Item -ItemType Directory -Path $InstallDir | Out-Null
  }
  $InstallDir = (Resolve-Path -LiteralPath $InstallDir).Path

  # Taken with the lock held, so that no other install test is in it.
  # Cygwin setup writes the folder as it is given, cygwin1.dll where it really is.
  $installRoots = @($InstallDir, (Get-OutsideRealPath -Path $InstallDir) | ForEach-Object { Join-Path $_ 'system' })
  $outsideBefore = Get-OutsideState

  # ---------------------------------------------------------------------------
  # Pack the local LFTP4WIN-CORE checkout the same way GitHub packs master.zip
  # ---------------------------------------------------------------------------
  $coreZip = $null
  if ($CorePath) {
    $CorePath = (Resolve-Path -LiteralPath $CorePath).Path
    $coreZip = Join-Path $tempRoot "lftp4win-core-$runId.zip"
    # "git stash create" returns a commit holding the tracked files as they are
    # on disk, without changing the checkout. It prints nothing when the
    # checkout has no changes.
    $tree = git -C $CorePath stash create 2>$null
    if (-not $tree) { $tree = 'HEAD' }
    git -C $CorePath archive --format=zip --prefix=LFTP4WIN-CORE-master/ -o $coreZip $tree
    if ($LASTEXITCODE -ne 0) { throw "git archive failed for $CorePath" }
    $CoreUrl = ([Uri]$coreZip).AbsoluteUri
  }

  Write-Host "Installer : $InstallerPath"
  Write-Host "CORE      : $(if ($CoreUrl) { $CoreUrl } else { 'installer default' })"
  Write-Host "Install to: $InstallDir"
  Write-Host ''

  # ---------------------------------------------------------------------------
  # Run the installer the way a user does: from its own folder
  # ---------------------------------------------------------------------------
  Copy-Item -LiteralPath $InstallerPath -Destination $InstallDir

  $savedCoreUrl = $env:LFTP4WIN_CORE_URL
  $savedUnattended = $env:LFTP4WIN_UNATTENDED
  $env:LFTP4WIN_UNATTENDED = '1'
  if ($CoreUrl) { $env:LFTP4WIN_CORE_URL = $CoreUrl }

  Push-Location -LiteralPath $InstallDir
  try {
    # ".\" because cmd does not look in the current folder for a bare name when
    # NoDefaultCurrentDirectoryInExePath is set.
    & $env:ComSpec /d /c '.\LFTP4WIN-installer.cmd'
    $installExit = $LASTEXITCODE
  } finally {
    Pop-Location
    $env:LFTP4WIN_CORE_URL = $savedCoreUrl
    $env:LFTP4WIN_UNATTENDED = $savedUnattended
  }

  # ---------------------------------------------------------------------------
  # Checks
  # ---------------------------------------------------------------------------
  $results = New-Object System.Collections.Generic.List[object]

  function Test-That {
    param([string]$Name, [scriptblock]$Condition)
    $passed = $false
    $detail = ''
    try { $passed = [bool](& $Condition) } catch { $detail = " ($($_.Exception.Message))" }
    $results.Add([pscustomobject]@{ Name = $Name; Passed = $passed })
    if ($passed) {
      Write-Host "[PASS] $Name"
    } else {
      Write-Host "[FAIL] $Name$detail"
      if ($env:GITHUB_ACTIONS) { Write-Host "::error title=Install test::$Name$detail" }
    }
  }

  function Get-InstallPath {
    param([string]$Relative)
    Join-Path $InstallDir $Relative
  }

  # Runs bash from the install with the same environment the launchers set.
  # Returns what bash wrote to standard output and sets $script:bashExit.
  function Invoke-InstalledBash {
    param([string[]]$BashArgs)
    $names = 'LFTP4WIN_BASE', 'LFTP4WIN_ROOT', 'PATH', 'USERNAME', 'HOME', 'GROUP', 'GRP', 'SHELL', 'CHERE_INVOKING'
    $saved = @{}
    foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
    try {
      $env:LFTP4WIN_BASE = "$InstallDir\"
      $env:LFTP4WIN_ROOT = "$InstallDir\system"
      $env:PATH = "$InstallDir\system\bin"
      $env:USERNAME = 'LFTP4WIN'
      $env:HOME = "$InstallDir\home"
      $env:GROUP = 'None'
      $env:GRP = $null
      $env:SHELL = '/bin/bash'
      # With this set, a login shell stays in the caller's folder, and the first
      # start then deletes ../docs and ../README.md there.
      $env:CHERE_INVOKING = $null
      & "$InstallDir\system\bin\bash.exe" @BashArgs
      $script:bashExit = $LASTEXITCODE
    } finally {
      # Since PowerShell 7.5, setting one to $null through .NET leaves it there, empty.
      foreach ($name in $names) {
        if ($null -eq $saved[$name]) { Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue }
        else { Set-Item -LiteralPath "Env:$name" -Value $saved[$name] }
      }
    }
  }

  Write-Host ''
  Write-Host '== Installer'
  Test-That 'installer exits 0' { $installExit -eq 0 }

  Write-Host ''
  Write-Host '== Cygwin'
  $cygwinFiles = @(
    'system\bin\bash.exe'
    'system\bin\mintty.exe'
    'system\bin\lftp.exe'
    'system\bin\curl.exe'
    'system\bin\wget.exe'
    'system\bin\bsdtar.exe'
    'system\bin\ssh.exe'
    'system\bin\ssh-pageant.exe'
    'system\bin\sshpass.exe'
  )
  foreach ($file in $cygwinFiles) {
    Test-That "installed: $file" { Test-Path -LiteralPath (Get-InstallPath $file) }
  }
  Test-That 'fstab mounts /cygdrive' {
    (Get-Content -LiteralPath (Get-InstallPath 'system\etc\fstab') -Raw) -match 'none /cygdrive cygdrive'
  }
  Test-That 'passwd maps the user to LFTP4WIN' {
    (Get-Content -LiteralPath (Get-InstallPath 'system\etc\passwd') -TotalCount 1) -like 'LFTP4WIN:*'
  }
  Test-That 'group file is not empty' { (Get-Item -LiteralPath (Get-InstallPath 'system\etc\group')).Length -gt 0 }

  Write-Host ''
  Write-Host '== Files the installer generates'
  foreach ($file in 'LFTP4WIN-terminal.cmd', 'LFTP4WIN-updater.cmd', 'system\portable-init.sh') {
    Test-That "generated: $file" { (Get-Item -LiteralPath (Get-InstallPath $file)).Length -gt 0 }
  }
  Test-That 'portable-init.sh has unix line endings' {
    [IO.File]::ReadAllBytes((Get-InstallPath 'system\portable-init.sh')) -notcontains 13
  }
  Test-That 'the updater keeps Cygwin setup out of the registry' {
    (Get-Content -LiteralPath (Get-InstallPath 'LFTP4WIN-updater.cmd') -Raw) -match '--no-write-registry \^'
  }

  Write-Host ''
  Write-Host '== LFTP4WIN-CORE skeleton'
  $coreFiles = @(
    'system\.core-installed'
    'system\.core-cleanup'
    'system\.core-update-excludes'
    'system\.core-update-requirements'
    'Double Click Me - WinSCP Startup.cmd'
    'LFTP4WIN-import.cmd'
    'home\.bashrc'
    'system\etc\lftp.conf'
    'system\scripts\lftpsync.sh'
    'system\applications\winscp\WinSCP.exe'
    'system\applications\kitty\kageant.exe'
    'system\applications\conemu\ConEmu64.exe'
  )
  foreach ($file in $coreFiles) {
    Test-That "skeleton: $file" { Test-Path -LiteralPath (Get-InstallPath $file) }
  }

  Write-Host ''
  Write-Host '== Nothing left behind that should not ship'
  $unwanted = @(
    '.github'
    '.agents'
    '.claude'
    '.gemini'
    '.mcp.json'
    'AGENTS.md'
    'CLAUDE.md'
    'tools'
    '.gitattributes'
    'README.md'
    'LICENSE.txt'
    'docs'
    'system\.pkg-cache'
    'system\Cygwin.bat'
    'system\tmp\lftp4win_core.zip'
    'system\tmp\setup-x86_64.exe'
  )
  foreach ($file in $unwanted) {
    Test-That "absent: $file" { -not (Test-Path -LiteralPath (Get-InstallPath $file)) }
  }

  Write-Host ''
  Write-Host '== First start'
  if (Test-Path -LiteralPath (Get-InstallPath 'system\bin\bash.exe')) {
    Invoke-InstalledBash '-li', (Get-InstallPath 'system\portable-init.sh') | Out-Host
    $initExit = $script:bashExit
    Test-That 'portable-init.sh exits 0' { $initExit -eq 0 }
    Test-That 'passwd still maps the user to LFTP4WIN' {
      (Get-Content -LiteralPath (Get-InstallPath 'system\etc\passwd') -TotalCount 1) -like 'LFTP4WIN:*'
    }
    Test-That 'apt-cyg downloaded to ~/bin' {
      (Get-Content -LiteralPath (Get-InstallPath 'home\bin\apt-cyg') -TotalCount 1) -like '#!*'
    }

    $lftpVersion = (Invoke-InstalledBash '-lc', 'lftp --version') -join "`n"
    $lftpExit = $script:bashExit
    Test-That 'lftp runs from a login shell' { $lftpExit -eq 0 -and $lftpVersion -match 'LFTP' }
  } else {
    Test-That 'bash is there to run the first start' { $false }
  }

  Write-Host ''
  Write-Host '== Nothing changed outside the folder'
  # One failed check for each difference, so that a change somebody else made
  # to this PC meanwhile can be told from one the install made.
  $outsideAfter = Get-OutsideState
  # Cygwin always writes this one, so not seeing it means looking in the wrong place.
  Test-That 'outside: the value Cygwin always writes is seen' {
    @($outsideAfter.Keys | Where-Object {
      $_ -match '\\Cygwin\\Installations\\' -and (Test-OutsideRoot -Data ($outsideAfter[$_] -replace '^String:') -Root $installRoots)
    }).Count -gt 0
  }
  $outsideChanges = @(Compare-OutsideState -Before $outsideBefore -After $outsideAfter -AllowedInstallRoot $installRoots)
  foreach ($change in $outsideChanges) { Test-That "outside: $change" { $false } }
  if (-not $outsideChanges.Count) { Test-That 'outside: nothing changed' { $true } }

  # ---------------------------------------------------------------------------
  # Summary
  # ---------------------------------------------------------------------------
  $failed = @($results | Where-Object { -not $_.Passed })
  $passedCount = $results.Count - $failed.Count

  Write-Host ''
  Write-Host "$passedCount of $($results.Count) checks passed"

  if ($env:GITHUB_STEP_SUMMARY) {
    $summary = @("### Install test: $passedCount of $($results.Count) checks passed", '')
    if ($failed.Count) {
      $summary += '| Failed check |'
      $summary += '| --- |'
      $summary += $failed | ForEach-Object { "| $($_.Name) |" }
    }
    $summary | Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Encoding utf8
  }

  if ($coreZip) { Remove-Item -LiteralPath $coreZip -Force -ErrorAction SilentlyContinue }

  if ($failed.Count) {
    Write-Host "Install kept for inspection: $InstallDir"
    exit 1
  }

  if (-not $Keep) {
    try {
      Remove-Item -LiteralPath $InstallDir -Recurse -Force
    } catch {
      Write-Warning "Could not remove ${InstallDir}: $($_.Exception.Message)"
    }
  }
  exit 0
} finally {
  try {
    Restore-OutsideRegistry -Before $outsideBefore -InstallRoot $installRoots | ForEach-Object { Write-Host "Registry: $_" }
  } finally {
    $lock.Dispose()
  }
}
