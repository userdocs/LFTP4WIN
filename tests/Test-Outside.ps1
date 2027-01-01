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
  Test-That 'or one for each place the install has been in' {
    $after = $before + @{ "$installations\0123" = "String:\??\$root"; "$installations\0456" = 'String:\??\C:\Temp\moved\system'; "$installations\0789" = "String:\??\$root" }
    @(Compare-OutsideState -Before $before -After $after -AllowedInstallRoot $root, 'C:\Temp\moved\system' -AllowedPlaces 2).Count -eq 1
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

  $hash = '^\w+:sha256 [0-9a-f]{12}$'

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
  Test-That 'hides data when asked' { $hidden.Count -eq 5 -and @($hidden.Values -notmatch $hash).Count -eq 0 }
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
  Test-That 'an install known by two paths is found by either' {
    @(Restore-OutsideRegistry -Before $start -InstallRoot 'X:\system', $root -CygwinKey $scratch).Count -eq 1 -and
      $key.GetValueNames() -notcontains 'added'
  }
  Test-That 'does nothing without an install folder' {
    $key.SetValue('added', $root)
    @(Restore-OutsideRegistry -Before $start -InstallRoot @() -CygwinKey $scratch).Count -eq 0 -and $key.GetValue('added') -ceq $root
  }
  $key.Dispose()

  Write-Host '== Shortcut reader'
  $menu = Join-Path $work 'menu'
  $elsewhere = Join-Path $work 'elsewhere'
  New-Item -ItemType Directory -Path (Join-Path $menu 'inner\deep'), $elsewhere | Out-Null
  $top = Join-Path $menu 'top.lnk'
  $link = Join-Path $menu 'inner\deep\a.lnk'
  foreach ($file in $top, $link, (Join-Path $menu 'note.txt'), (Join-Path $elsewhere 'b.lnk')) { Set-Content -LiteralPath $file -Value 'x' }
  $junction = Join-Path $menu 'junction'
  New-Item -ItemType Junction -Path $junction -Value $elsewhere | Out-Null
  Test-That 'finds only what is directly in the folder' {
    (Get-OutsideShortcutState -Folder $menu).Keys -join ' ' -eq "lnk:$top"
  }
  $state = Get-OutsideShortcutState -Recurse -Folder $menu, (Join-Path $work 'missing'), ''
  Test-That 'finds subfolders too when asked, but does not follow a junction' {
    $state.Count -eq 2 -and $state.ContainsKey("lnk:$top") -and $state.ContainsKey("lnk:$link")
  }
  Test-That 'sees a shortcut being rewritten with the same size' {
    (Get-Item -LiteralPath $link).LastWriteTimeUtc = [DateTime]::UtcNow.AddMinutes(1)
    $now = Get-OutsideShortcutState -Recurse -Folder $menu
    $changes = @(Compare-OutsideState -Before $state -After $now -AllowedInstallRoot $root)
    $changes.Count -eq 1 -and $changes[0].StartsWith("changed: lnk:$link = ")
  }

  Test-That 'two names that only a dictionary calls equal stay two' {
    # Windows PowerShell's own @{} takes these for the same name.
    $folder = Join-Path $work 'names'
    New-Item -ItemType Directory -Path $folder | Out-Null
    foreach ($name in "stra$([char]0xDF)e.lnk", 'strasse.lnk') { Set-Content -LiteralPath (Join-Path $folder $name) -Value 'x' }
    (Get-OutsideShortcutState -Folder $folder).Count -eq 2
  }

  Write-Host '== Profile reader'
  $profileDir = Join-Path $work 'profile'
  New-Item -ItemType Directory -Path (Join-Path $profileDir '.ssh\keys'), (Join-Path $profileDir '.local\share') | Out-Null
  foreach ($file in '.bashrc', '.other', '.ssh\known_hosts', '.ssh\keys\k') { Set-Content -LiteralPath (Join-Path $profileDir $file) -Value 'x' }
  $names = '.bashrc', '.ssh', '.lftp', '.local', '.local\share\lftp'
  $state = Get-OutsideProfileState -Folder $profileDir -Name $names

  # The differences between the profile now and as it was first read.
  function Get-ProfileChange {
    $now = Get-OutsideProfileState -Folder $profileDir -Name $names
    @(Compare-OutsideState -Before $state -After $now -AllowedInstallRoot $root)
  }

  Test-That 'reads the named files and one level of a named folder' {
    (($state.Keys | Sort-Object) -join ' ') -eq
      'profile:.bashrc profile:.local profile:.local\share profile:.ssh profile:.ssh\keys profile:.ssh\known_hosts'
  }
  Test-That 'sees a file being created' {
    Set-Content -LiteralPath (Join-Path $profileDir '.ssh\config') -Value 'x'
    @((Get-ProfileChange) -like 'added: profile:.ssh\config = *').Count -eq 1
  }
  Test-That 'sees a file being changed with the same size' {
    (Get-Item -LiteralPath (Join-Path $profileDir '.bashrc') -Force).LastWriteTimeUtc = [DateTime]::UtcNow.AddMinutes(1)
    @((Get-ProfileChange) -like 'changed: profile:.bashrc = *').Count -eq 1
  }
  Test-That 'sees a named folder being created' {
    New-Item -ItemType Directory -Path (Join-Path $profileDir '.lftp') | Out-Null
    @((Get-ProfileChange) -like 'added: profile:.lftp = *').Count -eq 1
  }
  Test-That 'sees a named folder being created further down' {
    New-Item -ItemType Directory -Path (Join-Path $profileDir '.local\share\lftp') | Out-Null
    @((Get-ProfileChange) -like 'added: profile:.local\share\lftp = *').Count -eq 1
  }
  Test-That 'a link to a missing folder does not stop it' {
    $gone = Join-Path $work 'gone'
    New-Item -ItemType Directory -Path $gone | Out-Null
    New-Item -ItemType Junction -Path (Join-Path $profileDir '.gnupg') -Value $gone | Out-Null
    [IO.Directory]::Delete($gone)
    $null -ne (Get-OutsideProfileState -Folder $profileDir -Name '.gnupg')
  }

  Write-Host '== Real path'
  # The temp folder can itself be reached through a link or a short name.
  $real = Get-OutsideRealPath -Path $elsewhere
  Test-That 'a folder is found under its own name' { $real -like '?:\*\elsewhere' }
  Test-That 'a junction gives the folder it leads to' { (Get-OutsideRealPath -Path $junction) -eq $real }
  $longDir = Join-Path $work 'a long folder name'
  New-Item -ItemType Directory -Path $longDir | Out-Null
  $shortDir = (New-Object -ComObject Scripting.FileSystemObject).GetFolder($longDir).ShortPath
  if ($shortDir -match '~[^\\]*$') {
    Test-That 'a short name gives the long one' { (Get-OutsideRealPath -Path $shortDir) -like '*\a long folder name' }
  } else {
    Write-Host 'SKIP  this drive makes no short names, so the long form of one was not checked'
  }
  Test-That 'a missing folder is an error' {
    try { Get-OutsideRealPath -Path (Join-Path $work 'missing') | Out-Null; $false } catch { $true }
  }
  Write-Host '== This machine'
  $clock = [Diagnostics.Stopwatch]::StartNew()
  $first = Get-OutsideState
  $seconds = $clock.Elapsed.TotalSeconds
  Test-That ('a snapshot takes under 10 seconds ({0:n1})' -f $seconds) { $seconds -lt 10 }
  foreach ($kind in 'reg:HKCU\Environment\', 'reg:HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment\', 'task:\', "lnk:$([Environment]::GetFolderPath('CommonPrograms'))\") {
    Test-That "it holds $kind" { @($first.Keys | Where-Object { $_.StartsWith($kind, 'OrdinalIgnoreCase') }).Count -gt 0 }
  }
  Test-That 'it hides every environment value' {
    @($first.Keys | Where-Object { $_ -match '^reg:(HKCU\\Environment|HKLM\\SYSTEM)\\' -and $first[$_] -notmatch $hash }).Count -eq 0
  }
  Test-That 'two in a row are the same' {
    # An install test can be running beside this one, so try up to three times.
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
  # Taken away first, so that nothing is deleted through them.
  foreach ($path in 'menu\junction', 'profile\.gnupg') {
    try { [IO.Directory]::Delete((Join-Path $work $path)) } catch [IO.IOException] { }
  }
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

if ($env:GITHUB_ACTIONS -and $PSVersionTable.PSVersion.Major -ge 6) { & "$PSHOME\pwsh.exe" -NoProfile -File (Join-Path $PSScriptRoot "Trial.ps1") }

if ($PSVersionTable.PSVersion.Major -ge 6) {
  Write-Host ''
  & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath
  if ($LASTEXITCODE -ne 0) { $failed++ }
}

if ($failed) { exit 1 }
exit 0
