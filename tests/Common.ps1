#Requires -Version 5.1
<#
.SYNOPSIS
  What the tests that make a real install must do in the same way.

.DESCRIPTION
  Dot-source this file, with a title for the results. Test-Install.ps1 and
  Test-Compat.ps1 use it.

.PARAMETER TestTitle
  The name the results are shown under on GitHub.
#>
param([Parameter(Mandatory)][string]$TestTitle)

# What Test-That has found so far.
$results = New-Object System.Collections.Generic.List[object]

# Only one install test runs at a time on this machine. The lock is a file held
# open for the calling script alone, and Windows lets go of it when the script
# ends, however it ends. Gives the open file, or ends the script with code 3.
function Enter-InstallTestLock {
  param([Parameter(Mandatory)][int]$TimeoutMinutes)
  # The same name as in Test-Lock.ps1.
  $path = Join-Path ([IO.Path]::GetTempPath()) 'lftp4win-install-test.lock'
  $deadline = [DateTime]::UtcNow.AddMinutes($TimeoutMinutes)
  $saidWaiting = $false
  while ($true) {
    try {
      return [IO.File]::Open($path, 'OpenOrCreate', 'ReadWrite', 'None')
    } catch [IO.IOException] {
      if ([DateTime]::UtcNow -ge $deadline) {
        Write-Host "Another install test is running, and it did not finish within $TimeoutMinutes minutes. Nothing was installed."
        exit 3
      }
      if (-not $saidWaiting) {
        Write-Host 'Another install test is running. Waiting for it to finish...'
        $saidWaiting = $true
      }
      Start-Sleep -Seconds 5
    }
  }
}

# Makes the folder to install into, or takes an empty one. Gives its full path.
function New-InstallFolder {
  param([Parameter(Mandatory)][string]$Path)
  if (Test-Path -LiteralPath $Path) {
    if (Get-ChildItem -LiteralPath $Path -Force | Select-Object -First 1) {
      throw "Install folder is not empty: $Path"
    }
  } else {
    New-Item -ItemType Directory -Path $Path | Out-Null
  }
  # Without the backslash that Resolve-Path keeps, so that a name can be added to.
  (Resolve-Path -LiteralPath $Path).Path.TrimEnd('\')
}

# Packs a local LFTP4WIN-CORE checkout the same way GitHub packs master.zip.
# A marker is a file that is put into the zip's system folder, to show later
# that this zip was unpacked and not another.
function New-CoreArchive {
  param([Parameter(Mandatory)][string]$CorePath, [Parameter(Mandatory)][string]$Destination, [string]$Marker)
  $CorePath = (Resolve-Path -LiteralPath $CorePath).Path
  $folder = 'LFTP4WIN-CORE-master/'
  $add = if ($Marker) { "--prefix=${folder}system/", "--add-file=$Marker" }
  # "git stash create" returns a commit holding the tracked files as they are
  # on disk, without changing the checkout. It prints nothing when the
  # checkout has no changes.
  $tree = git -C $CorePath stash create 2>$null
  if (-not $tree) { $tree = 'HEAD' }
  git -C $CorePath archive --format=zip @add "--prefix=$folder" -o $Destination $tree
  if ($LASTEXITCODE -ne 0) { throw "git archive failed for $CorePath" }
}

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
    if ($env:GITHUB_ACTIONS) { Write-Host "::error title=$TestTitle::$Name$detail" }
  }
}

# Prints the summary, here and on GitHub. Gives the number of failed checks.
function Complete-Checks {
  $failed = @($results | Where-Object { -not $_.Passed })
  $passedCount = $results.Count - $failed.Count

  Write-Host ''
  Write-Host "$passedCount of $($results.Count) checks passed"

  if ($env:GITHUB_STEP_SUMMARY) {
    $summary = @("### ${TestTitle}: $passedCount of $($results.Count) checks passed", '')
    if ($failed.Count) {
      $summary += '| Failed check |'
      $summary += '| --- |'
      $summary += $failed | ForEach-Object { "| $($_.Name) |" }
    }
    $summary | Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Encoding utf8
  }
  $failed.Count
}
