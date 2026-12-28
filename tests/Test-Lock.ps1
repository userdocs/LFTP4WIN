#Requires -Version 7
<#
.SYNOPSIS
  Checks that Test-Install.ps1 never runs two installs at the same time.

.DESCRIPTION
  Holds the lock that an install test takes, then starts Test-Install.ps1 and
  checks that it does not begin. A stand-in installer is used throughout, so
  nothing is installed even if the lock fails to hold.
#>
$ErrorActionPreference = 'Stop'

# The same path as in Test-Install.ps1.
$lockPath = Join-Path ([IO.Path]::GetTempPath()) 'lftp4win-install-test.lock'
$testInstall = Join-Path $PSScriptRoot 'Test-Install.ps1'

$work = Join-Path ([IO.Path]::GetTempPath()) ('lftp4win-locktest-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path (Join-Path $work 'stub') | Out-Null
$stub = Join-Path $work 'stub\LFTP4WIN-installer.cmd'
$ran = Join-Path $work 'ran.txt'
Set-Content -LiteralPath $stub -Value "@echo ran> `"$ran`"", '@exit /b 1'

$failed = 0
function Test-That {
  param([string]$Name, [bool]$Passed)
  if ($Passed) { Write-Host "[PASS] $Name" } else { Write-Host "[FAIL] $Name"; $script:failed++ }
}

# Wait for any install test that is running now, then hold the lock ourselves.
$held = $null
while (-not $held) {
  try { $held = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None') }
  catch [IO.IOException] { Start-Sleep -Seconds 5 }
}

try {
  Write-Host '== Lock held, no waiting allowed'
  $output = pwsh -NoProfile -File $testInstall -InstallerPath $stub -InstallDir (Join-Path $work 'refused') -LockTimeoutMinutes 0 2>&1 | Out-String
  Test-That 'exits with code 3' ($LASTEXITCODE -eq 3)
  Test-That 'says another install test is running' ($output -match 'Another install test is running')
  Test-That 'did not run the installer' (-not (Test-Path -LiteralPath $ran))
  Test-That 'did not create the install folder' (-not (Test-Path -LiteralPath (Join-Path $work 'refused')))

  Write-Host '== Lock held, waiting allowed'
  $waiting = Start-Process pwsh -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-File', $testInstall, '-InstallerPath', $stub, '-InstallDir', (Join-Path $work 'waited'), '-LockTimeoutMinutes', '5'
  )
  Start-Sleep -Seconds 8
  Test-That 'is still waiting while the lock is held' (-not $waiting.HasExited -and -not (Test-Path -LiteralPath $ran))
} finally {
  $held.Dispose()
}

Write-Host '== Lock released'
$finished = $waiting -and $waiting.WaitForExit(60000)
Test-That 'starts once the lock is free' ($finished -and (Test-Path -LiteralPath $ran))
if ($waiting -and -not $waiting.HasExited) { $waiting.Kill() }

Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
exit ($failed ? 1 : 0)
