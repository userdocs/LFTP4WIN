#Requires -Version 7
<#
.SYNOPSIS
  Checks that Test-Install.ps1 and Test-Compat.ps1 never install at the same time.

.DESCRIPTION
  Holds the lock that an install test takes, then starts the tests and checks
  that they do not begin. Nothing is installed even if the lock fails to hold:
  Test-Install.ps1 gets a stand-in installer, and Test-Compat.ps1 a folder it
  must refuse because it is not empty.

  Everything here runs with a temp folder of its own, and so with a lock file of
  its own. With the real one, an install test that is waiting could take the lock
  the moment it is let go, and the test under check would not get its turn.
#>
$ErrorActionPreference = 'Stop'

$testInstall = Join-Path $PSScriptRoot 'Test-Install.ps1'
$testCompat = Join-Path $PSScriptRoot 'Test-Compat.ps1'

$work = Join-Path ([IO.Path]::GetTempPath()) ('lftp4win-locktest-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path (Join-Path $work 'stub'), (Join-Path $work 'temp'), (Join-Path $work 'full') | Out-Null
$stub = Join-Path $work 'stub\LFTP4WIN-installer.cmd'
$ran = Join-Path $work 'ran.txt'
Set-Content -LiteralPath $stub -Value "@echo ran> `"$ran`"", '@exit /b 1'
Set-Content -LiteralPath (Join-Path $work 'full\file.txt') -Value 'not empty'

# Windows takes TMP before TEMP. The tests started below inherit both. They are
# put back at the end, for whoever runs this in an open window.
$savedTmp = $env:TMP
$savedTemp = $env:TEMP
$env:TMP = $env:TEMP = Join-Path $work 'temp'
# The same name as in Common.ps1.
$lockPath = Join-Path ([IO.Path]::GetTempPath()) 'lftp4win-install-test.lock'
$failed = 0
function Test-That {
  param([string]$Name, [bool]$Passed)
  if ($Passed) { Write-Host "[PASS] $Name" } else { Write-Host "[FAIL] $Name"; $script:failed++ }
}

$held = $null
$waiting = $null

try {
  $held = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')

  Write-Host '== Lock held, no waiting allowed'
  $output = pwsh -NoProfile -File $testInstall -InstallerPath $stub -InstallDir (Join-Path $work 'refused') -LockTimeoutMinutes 0 2>&1 | Out-String
  Test-That 'exits with code 3' ($LASTEXITCODE -eq 3)
  Test-That 'says another install test is running' ($output -match 'Another install test is running')
  Test-That 'did not run the installer' (-not (Test-Path -LiteralPath $ran))
  Test-That 'did not create the install folder' (-not (Test-Path -LiteralPath (Join-Path $work 'refused')))

  Write-Host '== Lock held, the test of an older install'
  $output = pwsh -NoProfile -File $testCompat -CorePath $work -InstallDir (Join-Path $work 'full') -LockTimeoutMinutes 0 2>&1 | Out-String
  Test-That 'exits with code 3' ($LASTEXITCODE -eq 3)
  Test-That 'says another install test is running' ($output -match 'Another install test is running')

  Write-Host '== Lock held, waiting allowed'
  # Its checks fail, because the installer is a stand-in. On GitHub they would be in the summary of this job.
  $env:GITHUB_STEP_SUMMARY = $null
  $waiting = Start-Process pwsh -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-File', $testInstall, '-InstallerPath', $stub, '-InstallDir', (Join-Path $work 'waited'), '-LockTimeoutMinutes', '5'
  )
  Start-Sleep -Seconds 8
  Test-That 'is still waiting while the lock is held' (-not $waiting.HasExited -and -not (Test-Path -LiteralPath $ran))
} finally {
  if ($held) { $held.Dispose() }
  $env:TMP = $savedTmp
  $env:TEMP = $savedTemp
}

Write-Host '== Lock released'
$finished = $waiting -and $waiting.WaitForExit(60000)
Test-That 'starts once the lock is free' ($finished -and (Test-Path -LiteralPath $ran))
if ($waiting -and -not $waiting.HasExited) { $waiting.Kill() }

Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
exit ($failed ? 1 : 0)
