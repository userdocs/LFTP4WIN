#Requires -Version 5.1
<#
.SYNOPSIS
  What the tests of the installer must do in the same way.

.DESCRIPTION
  Dot-source this file, with a title for the results. Test-Install.ps1 and
  Test-Compat.ps1, which make real installs, use it, and so do Test-Features.ps1
  and Test-Download.ps1, which do not.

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

# Starts a line of cmd in a folder, with no window. Not with Start-Process, which takes a [ in the name of a folder for a wildcard.
function Start-Batch {
  param([string]$Folder, [string]$Line)
  $start = New-Object Diagnostics.ProcessStartInfo $env:ComSpec, "/d /c `"$Line`""
  $start.WorkingDirectory = $Folder
  $start.UseShellExecute = $false
  $start.CreateNoWindow = $true
  [Diagnostics.Process]::Start($start)
}

# Runs a line of cmd in a folder with no window, and stops it when
# it takes too long.
function Invoke-Batch {
  param([string]$Folder, [string]$Log, [string]$Line, [int]$TimeoutSeconds)
  $process = Start-Batch -Folder $Folder -Line "$Line > `"$log`" 2>&1"
  $inTime = $process.WaitForExit($TimeoutSeconds * 1000)
  if (-not $inTime) {
    taskkill.exe /pid $process.Id /t /f | Out-Null
    Write-Host "       Stopped after $TimeoutSeconds seconds."
  }
  # Shared, because a program that got away can still have the log open.
  $reader = New-Object IO.StreamReader ([IO.File]::Open($log, 'Open', 'Read', 'ReadWrite'))
  try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
  [pscustomobject]@{ Exit = if ($inTime) { $process.ExitCode }; Text = $text }
}

# What system\etc\nsswitch.conf must hold in an install: the golden file, with the home folder there in it.
function Get-ExpectedAccountFile {
  param([string]$InstallDir)
  $homeDir = '/cygdrive/' + $InstallDir.Substring(0, 1).ToLowerInvariant() + $InstallDir.Substring(2).Replace('\', '/') + '/home'
  [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'golden\nsswitch.conf')).Replace('{HOME}', $homeDir.Replace('%', '%%').Replace(' ', '%_'))
}

# Copies a script with one piece of text in it replaced, the first of as many
# as expected. Every other byte stays, line endings too.
function Copy-Replaced {
  param([string]$Source, [string]$Destination, [string]$Old, [string]$New, [int]$Expected = 1)
  $latin1 = [Text.Encoding]::GetEncoding(28591)
  $text = $latin1.GetString([IO.File]::ReadAllBytes($Source))
  $count = ([regex]::Matches($text, [regex]::Escape($Old))).Count
  if ($count -ne $Expected) { throw "Expected $Expected of '$Old' in $Source, found $count." }
  $at = $text.IndexOf($Old, [StringComparison]::Ordinal)
  [IO.File]::WriteAllBytes($Destination, $latin1.GetBytes($text.Substring(0, $at) + $New + $text.Substring($at + $Old.Length)))
}

# The files and folders in an install that have permissions of their own: inheritance is off, or a rule is not an
# inherited one. Windows gives a new folder such a rule for its owner, which does not count. Links are not looked at. What a program puts in system\tmp is left out, because the mount table gives those some.
function Get-OwnPermissionItem {
  param([Parameter(Mandatory)][string]$InstallDir)
  $private = "$InstallDir\system\tmp\"
  foreach ($item in Get-ChildItem -LiteralPath $InstallDir -Recurse -Force) {
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint -or $item.FullName.StartsWith($private, 'OrdinalIgnoreCase')) { continue }
    $type = if ($item.PSIsContainer) { 'DirectorySecurity' } else { 'FileSecurity' }
    $security = New-Object "Security.AccessControl.$type" $item.FullName, 'Access, Owner'
    $sid = [Security.Principal.SecurityIdentifier]
    $owner = $security.GetOwner($sid)
    if ($security.AreAccessRulesProtected -or ($security.GetAccessRules($true, $false, $sid) | Where-Object { $_.IdentityReference -ne $owner })) {
      ".$($item.FullName.Substring($InstallDir.Length)) $($security.GetSecurityDescriptorSddlForm('Access'))"
    }
  }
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

function Test-NoOwnPermission {
  param([string]$When, [string]$InstallDir)
  $own = @(Get-OwnPermissionItem -InstallDir $InstallDir)
  $own | Select-Object -First 8 | ForEach-Object { Write-Host "       $_" }
  Test-That "${When}: nothing in the install has permissions of its own ($($own.Count))" { -not $own.Count }
}

# Gives a file or folder permissions of its own, and says later whether it still has them.
function Set-OwnPermission { param([string]$Path) & "$env:SystemRoot\System32\icacls.exe" $Path /inheritance:d /q | Out-Null }
function Test-OwnPermission { param([string]$Path) (New-Object Security.AccessControl.FileSecurity $Path, 'Access').AreAccessRulesProtected }

# Only Windows PowerShell can still make a program out of C#.
function New-Program {
  param([string]$Source, [string]$Path, [string]$Type = 'ConsoleApplication')
  $file = "$Path.cs"
  [IO.File]::WriteAllText($file, $Source)
  $saved = $env:PSModulePath
  try {
    $env:PSModulePath = $null
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "Add-Type -TypeDefinition ([IO.File]::ReadAllText('$file')) -OutputAssembly '$Path' -OutputType $Type -ReferencedAssemblies System.Windows.Forms"
  } finally {
    $env:PSModulePath = $saved
  }
  if (-not (Test-Path -LiteralPath $Path)) { throw "Could not make $Path" }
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
