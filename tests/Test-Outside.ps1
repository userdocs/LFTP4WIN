#Requires -Version 5.1
<#
.SYNOPSIS
  Checks tests/Outside.ps1, which tells Test-Install.ps1 what an install
  changed outside its own folder. Installs nothing.

.DESCRIPTION
  The compare is checked with made-up snapshots. The readers and the registry
  clean-up are checked against a temp folder and a scratch registry key, and
  both are removed at the end. Nothing under Software\Cygwin is written.

  Test-Install.ps1 also runs in Windows PowerShell, so this script starts
  itself again there when PowerShell 7 runs it.
#>
$ErrorActionPreference = 'Stop'

$failed = 0
function Test-That {
  param([string]$Name, [scriptblock]$Condition)
  $passed = $false
  $detail = ''
  try { $passed = [bool](& $Condition) } catch { $detail = " ($($_.Exception.Message))" }
  if ($passed) { Write-Host "[PASS] $Name" } else { Write-Host "[FAIL] $Name$detail"; $script:failed++ }
}

Write-Host "== PowerShell $($PSVersionTable.PSVersion)"

. (Join-Path $PSScriptRoot 'Outside.ps1')

$runId = [Guid]::NewGuid().ToString('N').Substring(0, 8)
$work = Join-Path ([IO.Path]::GetTempPath()) "lftp4win-outside-$runId"
$scratch = "Software\LFTP4WIN-outside-selftest-$runId"
$user = [Microsoft.Win32.Registry]::CurrentUser

try {
  New-Item -ItemType Directory -Path $work | Out-Null

  Write-Host '== Compare'
  $root = 'C:\Temp\LFTP4WIN\system'
  $installations = 'reg:HKCU\Software\Cygwin\Installations'
  $before = @{
    'reg:HKCU\Software\Cygwin\setup\rootdir' = 'String:C:\old'
    'task:\Existing' = 'task'
  }

  # Compares $before with a copy of it that has the given entries set. An entry
  # set to $null is taken out.
  function Get-Change {
    param([hashtable]$Set)
    $after = $before.Clone()
    foreach ($name in $Set.Keys) {
      if ($null -eq $Set[$name]) { $after.Remove($name) } else { $after[$name] = $Set[$name] }
    }
    @(Compare-OutsideState -Before $before -After $after -AllowedInstallRoot $root)
  }

  Test-That 'no difference gives no line' { (Get-Change @{}).Count -eq 0 }
  Test-That 'an added entry is named' { (Get-Change @{ 'task:\New' = 'task' }) -join '' -eq 'added: task:\New = task' }
  Test-That 'a removed entry is named' { (Get-Change @{ 'task:\Existing' = $null }) -join '' -eq 'removed: task:\Existing = task' }
  Test-That 'a changed entry shows both values' {
    (Get-Change @{ 'reg:HKCU\Software\Cygwin\setup\rootdir' = 'String:C:\new' }) -join '' -eq
      'changed: reg:HKCU\Software\Cygwin\setup\rootdir = String:C:\old -> String:C:\new'
  }
  Test-That 'every difference gets its own line' { (Get-Change @{ 'task:\A' = 'task'; 'task:\B' = 'task' }).Count -eq 2 }
  Test-That 'the value Cygwin writes for this install is allowed' {
    (Get-Change @{ "$installations\0123" = "String:\??\$root" }).Count -eq 0
  }
  Test-That 'it is allowed in the machine hive' {
    (Get-Change @{ 'reg:HKLM\SOFTWARE\Cygwin\Installations\0123' = "String:\??\$root" }).Count -eq 0
  }
  Test-That 'it is allowed in another case and with other slashes' {
    (Get-Change @{ "$installations\0123" = 'String:\??\c:/temp/lftp4win/SYSTEM/' }).Count -eq 0
  }
  Test-That 'only one such value is allowed' {
    (Get-Change @{ "$installations\0123" = "String:\??\$root"; 'reg:HKLM\SOFTWARE\Cygwin\Installations\0123' = "String:\??\$root" }).Count -eq 1
  }
  Test-That 'a value for another install is not allowed' {
    (Get-Change @{ "$installations\0123" = 'String:\??\C:\Temp\LFTP4WIN2\system' }).Count -eq 1
  }
  Test-That 'this install elsewhere under Software\Cygwin is not allowed' {
    (Get-Change @{ 'reg:HKCU\Software\Cygwin\setup\x86_64\rootdir' = "String:$root" }).Count -eq 1
  }
  Test-That 'a changed value under Installations is not allowed' {
    $old = @{ "$installations\0123" = 'String:\??\C:\elsewhere' }
    $new = @{ "$installations\0123" = "String:\??\$root" }
    @(Compare-OutsideState -Before $old -After $new -AllowedInstallRoot $root).Count -eq 1
  }

  Write-Host '== Registry reader'
  $key = $user.CreateSubKey($scratch)
  $key.SetValue('plain', 'text')
  $key.SetValue('path', '%SystemRoot%\x', 'ExpandString')
  $key.SetValue('number', 7, 'DWord')
  $key.SetValue('', 'unnamed')
  $sub = $key.CreateSubKey('one\two')
  $sub.SetValue('deep', 'value')
  $sub.Dispose()
  $state = Get-OutsideRegistryState -Key "HKCU\$scratch"
  Test-That 'reads a string' { $state["reg:HKCU\$scratch\plain"] -ceq 'String:text' }
  Test-That 'does not expand a path' { $state["reg:HKCU\$scratch\path"] -ceq 'ExpandString:%SystemRoot%\x' }
  Test-That 'reads a number' { $state["reg:HKCU\$scratch\number"] -ceq 'DWord:7' }
  Test-That 'reads the default value' { $state["reg:HKCU\$scratch\(default)"] -ceq 'String:unnamed' }
  Test-That 'reads subkeys' { $state["reg:HKCU\$scratch\one\two\deep"] -ceq 'String:value' }
  Test-That 'reads nothing else' { $state.Count -eq 5 }
  Test-That 'a missing key is empty' { (Get-OutsideRegistryState -Key "HKCU\$scratch\missing").Count -eq 0 }
  $hidden = Get-OutsideRegistryState -Key "HKCU\$scratch" -HashData
  Test-That 'hides data when asked' { -not ($hidden.Values -match 'text|SystemRoot|unnamed|value') }
  Test-That 'hidden data still shows a change' {
    $key.SetValue('plain', 'other')
    $now = Get-OutsideRegistryState -Key "HKCU\$scratch" -HashData
    @(Compare-OutsideState -Before $hidden -After $now -AllowedInstallRoot $root).Count -eq 1
  }

  Write-Host '== Registry clean-up'
  $key.SetValue('changed', 'C:\old')
  $key.SetValue('same', $root)
  $start = Get-OutsideRegistryState -Key "HKCU\$scratch", "HKLM\$scratch"
  $key.SetValue('changed', $root)
  $key.SetValue('added', "\??\$root")
  $key.SetValue('someone else', 'C:\other')
  $lines = @(Restore-OutsideRegistry -Before $start -InstallRoot $root -CygwinKey $scratch)
  Test-That 'removes a value the run added' { $key.GetValueNames() -notcontains 'added' }
  Test-That 'puts back a value the run changed' { $key.GetValue('changed') -ceq 'C:\old' }
  Test-That 'leaves a value that was there before' { $key.GetValue('same') -ceq $root }
  Test-That 'leaves a value that names another folder' { $key.GetValue('someone else') -ceq 'C:\other' }
  Test-That 'says what it did, one line each' { $lines.Count -eq 2 }
  Test-That 'does nothing without a first snapshot' {
    $key.SetValue('added', $root)
    @(Restore-OutsideRegistry -Before $null -InstallRoot $root -CygwinKey $scratch).Count -eq 0 -and $key.GetValue('added') -ceq $root
  }
  Test-That 'does nothing without an install folder' {
    @(Restore-OutsideRegistry -Before $start -InstallRoot @() -CygwinKey $scratch).Count -eq 0 -and $key.GetValue('added') -ceq $root
  }
  $key.Dispose()

  Write-Host '== Shortcut reader'
  $menu = Join-Path $work 'menu'
  New-Item -ItemType Directory -Path (Join-Path $menu 'inner\deep') | Out-Null
  $link = Join-Path $menu 'inner\deep\a.lnk'
  Set-Content -LiteralPath $link -Value 'x'
  Set-Content -LiteralPath (Join-Path $menu 'note.txt') -Value 'x'
  Test-That 'leaves subfolders alone unless asked' { (Get-OutsideShortcutState -Folder $menu).Count -eq 0 }
  $state = Get-OutsideShortcutState -Recurse -Folder $menu, (Join-Path $work 'missing'), ''
  Test-That 'finds a shortcut in a subfolder, and only that' { $state.Count -eq 1 -and $state.ContainsKey("lnk:$link") }
  Test-That 'sees a shortcut being rewritten' {
    Set-Content -LiteralPath $link -Value 'longer'
    (Get-OutsideShortcutState -Recurse -Folder $menu)["lnk:$link"] -ne $state["lnk:$link"]
  }

  Write-Host '== Profile reader'
  $profileDir = Join-Path $work 'profile'
  New-Item -ItemType Directory -Path (Join-Path $profileDir '.ssh\keys') | Out-Null
  Set-Content -LiteralPath (Join-Path $profileDir '.bashrc') -Value 'x'
  Set-Content -LiteralPath (Join-Path $profileDir '.other') -Value 'x'
  Set-Content -LiteralPath (Join-Path $profileDir '.ssh\known_hosts') -Value 'x'
  Set-Content -LiteralPath (Join-Path $profileDir '.ssh\keys\k') -Value 'x'
  $names = '.bashrc', '.ssh', '.lftp'
  $state = Get-OutsideProfileState -Folder $profileDir -Name $names
  Test-That 'reads the named files and one level of a named folder' {
    (($state.Keys | Sort-Object) -join ' ') -eq 'profile:.bashrc profile:.ssh profile:.ssh\keys profile:.ssh\known_hosts'
  }
  Test-That 'sees a file being created' {
    Set-Content -LiteralPath (Join-Path $profileDir '.ssh\config') -Value 'x'
    $now = Get-OutsideProfileState -Folder $profileDir -Name $names
    (Compare-OutsideState -Before $state -After $now -AllowedInstallRoot $root) -like 'added: profile:.ssh\config = *'
  }
  Test-That 'sees a file being changed' {
    Set-Content -LiteralPath (Join-Path $profileDir '.bashrc') -Value 'longer'
    (Get-OutsideProfileState -Folder $profileDir -Name $names)['profile:.bashrc'] -ne $state['profile:.bashrc']
  }
  Test-That 'sees a named folder being created' {
    New-Item -ItemType Directory -Path (Join-Path $profileDir '.lftp') | Out-Null
    (Get-OutsideProfileState -Folder $profileDir -Name $names).ContainsKey('profile:.lftp')
  }

  Write-Host '== Path forms'
  $longDir = Join-Path $work 'a long folder name'
  New-Item -ItemType Directory -Path $longDir | Out-Null
  Test-That 'an ordinary path is given back' { @(Get-OutsidePathForm -Path $longDir) -contains $longDir }
  $shortDir = (New-Object -ComObject Scripting.FileSystemObject).GetFolder($longDir).ShortPath
  if ($shortDir -match '~[^\\]*$') {
    Test-That 'a short path is also given in its long form' {
      # The temp folder itself can be in short form, so compare the end.
      $forms = @(Get-OutsidePathForm -Path $shortDir)
      $forms -contains $shortDir -and @($forms -like '*\a long folder name').Count -eq 1
    }
  } else {
    Write-Host 'SKIP  this drive makes no short names, so the long form of one was not checked'
  }

  Write-Host '== This machine'
  $clock = [Diagnostics.Stopwatch]::StartNew()
  $first = Get-OutsideState
  $seconds = $clock.Elapsed.TotalSeconds
  Test-That ('a snapshot takes under 10 seconds ({0:n1})' -f $seconds) { $seconds -lt 10 }
  foreach ($kind in 'reg:HKCU\Environment\', 'reg:HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment\', 'task:\', 'lnk:') {
    Test-That "it holds $kind" { @($first.Keys | Where-Object { $_.StartsWith($kind, 'OrdinalIgnoreCase') }).Count -gt 0 }
  }
  Test-That 'two in a row are the same' {
    # An install test can be running beside this one, so allow for one change.
    foreach ($attempt in 1..3) {
      $second = Get-OutsideState
      $changes = @(Compare-OutsideState -Before $first -After $second -AllowedInstallRoot @())
      if (-not $changes.Count) { return $true }
      $changes | ForEach-Object { Write-Host "       $_" }
      $first = $second
    }
    $false
  }

  Write-Host '== The scripts themselves'
  foreach ($file in 'Outside.ps1', 'Test-Outside.ps1', 'Test-Install.ps1') {
    # Windows PowerShell reads a script without a byte order mark as ANSI.
    Test-That "$file is plain ASCII with unix line endings" {
      $bytes = [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot $file))
      @($bytes | Where-Object { $_ -gt 126 -or $_ -eq 13 }).Count -eq 0
    }
  }
} finally {
  $user.DeleteSubKeyTree($scratch, $false)
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

if ($PSVersionTable.PSVersion.Major -ge 6) {
  Write-Host ''
  & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath
  if ($LASTEXITCODE -ne 0) { $failed++ }
}

if ($failed) { exit 1 }
exit 0
