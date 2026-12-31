#Requires -Version 5.1
<#
.SYNOPSIS
  Records what lies outside an install folder, and says what changed there.

.DESCRIPTION
  Dot-source this file. Test-Install.ps1 takes one snapshot before an install
  and one after the first start, and every difference is a failed check.
  tests/Test-Outside.ps1 checks the functions without installing anything.

  A snapshot is a hashtable. The name of an entry says what it is, for example
  "reg:HKCU\Software\Cygwin\setup\rootdir" or "lnk:C:\...\x.lnk", and its text
  is whatever must stay the same.

  Everything is read through .NET and COM. Test-Lock.ps1 gives a waiting test
  60 seconds, and Get-ScheduledTask and a recursive Get-ChildItem took over 10
  of them for each snapshot.
#>

# Every value under a registry key and its subkeys. A key that is not there
# gives nothing.
function Get-OutsideRegistryValue {
  param([Parameter(Mandatory)][string]$Key)
  $hive, $path = $Key -split '\\', 2
  # The 64-bit view, which is the one 64-bit Cygwin writes, whatever runs this.
  $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($(if ($hive -eq 'HKLM') { 'LocalMachine' } else { 'CurrentUser' }), 'Registry64')
  try {
    $todo = New-Object System.Collections.Generic.Stack[string]
    $todo.Push($path)
    while ($todo.Count) {
      $subKey = $todo.Pop()
      $open = $base.OpenSubKey($subKey)
      if (-not $open) { continue }
      try {
        foreach ($name in $open.GetValueNames()) {
          # Unexpanded: a path kept as %USERPROFILE%\x must compare as that.
          $data = $open.GetValue($name, $null, 'DoNotExpandEnvironmentNames')
          $text = if ($data -is [byte[]]) { [BitConverter]::ToString($data) } else { @($data) -join '|' }
          [pscustomobject]@{
            Hive  = $hive
            Key   = $subKey
            Name  = $name
            Entry = "reg:$hive\$subKey\$(if ($name) { $name } else { '(default)' })"
            Kind  = [string]$open.GetValueKind($name)
            Data  = $text
          }
        }
        foreach ($child in $open.GetSubKeyNames()) { $todo.Push("$subKey\$child") }
      } finally {
        $open.Dispose()
      }
    }
  } finally {
    $base.Dispose()
  }
}

# -HashData shows a value as a hash, so that a secret somebody keeps in an
# environment variable does not end up in a log.
function Get-OutsideRegistryState {
  param([Parameter(Mandatory)][string[]]$Key, [switch]$HashData)
  $state = @{}
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    foreach ($value in $Key | ForEach-Object { Get-OutsideRegistryValue -Key $_ }) {
      $data = $value.Data
      if ($HashData) {
        $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($data)))
        $data = 'sha256 ' + $hash.Replace('-', '').Substring(0, 12).ToLowerInvariant()
      }
      $state[$value.Entry] = "$($value.Kind):$data"
    }
  } finally {
    $sha.Dispose()
  }
  $state
}

# The names of all scheduled tasks this user can see, hidden ones included.
function Get-OutsideTaskState {
  $state = @{}
  $service = New-Object -ComObject Schedule.Service
  $service.Connect()
  $todo = New-Object System.Collections.Generic.Stack[object]
  $todo.Push($service.GetFolder('\'))
  while ($todo.Count) {
    $folder = $todo.Pop()
    foreach ($task in $folder.GetTasks(1)) { $state["task:$($task.Path)"] = 'task' }
    foreach ($child in $folder.GetFolders(0)) { $todo.Push($child) }
  }
  $state
}

# Size and time, which is enough to see a file being rewritten.
function Get-OutsideFileText {
  param([Parameter(Mandatory)][IO.FileInfo]$File)
  "$($File.Length) bytes, $($File.LastWriteTimeUtc.ToString('o'))"
}

# Every shortcut in the folders and, with -Recurse, in their subfolders.
function Get-OutsideShortcutState {
  param([AllowEmptyString()][string[]]$Folder, [switch]$Recurse)
  $state = @{}
  $todo = New-Object System.Collections.Generic.Stack[IO.DirectoryInfo]
  # GetFolderPath gives an empty string for a folder a machine does not have.
  foreach ($path in $Folder) { if ($path -and [IO.Directory]::Exists($path)) { $todo.Push([IO.DirectoryInfo]$path) } }
  while ($todo.Count) {
    $current = $todo.Pop()
    try { $items = $current.GetFileSystemInfos() } catch [UnauthorizedAccessException] { continue }
    foreach ($item in $items) {
      if ($item -is [IO.DirectoryInfo]) {
        # A junction can lead back up, or to a folder that is not a menu.
        if ($Recurse -and -not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $todo.Push($item) }
      } elseif ($item.Extension -eq '.lnk') {
        $state["lnk:$($item.FullName)"] = Get-OutsideFileText -File $item
      }
    }
  }
  $state
}

# The named files and folders in the profile. A folder is read one level deep:
# who writes further down in .cache or .config is not looked at, because other
# programs do so all the time.
function Get-OutsideProfileState {
  param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][string[]]$Name)
  $state = @{}
  foreach ($entry in $Name) {
    $path = Join-Path $Folder $entry
    if ([IO.File]::Exists($path)) {
      $state["profile:$entry"] = Get-OutsideFileText -File $path
    } elseif ([IO.Directory]::Exists($path)) {
      $state["profile:$entry"] = 'folder'
      try { $items = ([IO.DirectoryInfo]$path).GetFileSystemInfos() } catch [UnauthorizedAccessException] { continue }
      foreach ($item in $items) {
        $state["profile:$entry\$($item.Name)"] = if ($item -is [IO.FileInfo]) { Get-OutsideFileText -File $item } else { 'folder' }
      }
    }
  }
  $state
}

# Everything an install must leave alone, as one snapshot.
function Get-OutsideState {
  $parts = @(
    Get-OutsideRegistryState -Key 'HKCU\Software\Cygwin', 'HKLM\SOFTWARE\Cygwin'
    Get-OutsideRegistryState -HashData -Key 'HKCU\Environment', 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
    Get-OutsideTaskState
    # Not the folders somebody keeps on the desktop: one can be an LFTP4WIN in
    # use, which takes seconds to read and changes by itself.
    Get-OutsideShortcutState -Folder ([Environment]::GetFolderPath('DesktopDirectory')), ([Environment]::GetFolderPath('CommonDesktopDirectory'))
    Get-OutsideShortcutState -Recurse -Folder ([Environment]::GetFolderPath('StartMenu')), ([Environment]::GetFolderPath('CommonStartMenu'))
    Get-OutsideProfileState -Folder ([Environment]::GetFolderPath('UserProfile')) -Name @(
      '.bash_history', '.bashrc', '.bash_profile', '.profile', '.inputrc', '.minttyrc'
      '.ssh', '.gnupg', '.cache', '.config', '.local', '.lftp', '.lftprc', '.curlrc', '.wget-hsts', '.lesshst'
    )
  )
  $state = @{}
  foreach ($part in $parts) { foreach ($name in $part.Keys) { $state[$name] = $part[$name] } }
  $state
}

# A folder as given and, when part of it is a short name such as RUNNER~1, in
# its long form too. Windows can put a short name in TEMP, and Cygwin can write
# either form to the registry.
function Get-OutsidePathForm {
  param([Parameter(Mandatory)][string]$Path)
  $Path
  if ($Path -notlike '*~*') { return }
  $files = New-Object -ComObject Scripting.FileSystemObject
  $first, $rest = $Path.TrimEnd('\') -split '\\'
  $long = "$first\"
  foreach ($part in $rest) {
    if ($part -like '*~*') {
      foreach ($folder in [IO.Directory]::GetDirectories($long)) {
        if ($files.GetFolder($folder).ShortName -eq $part) { $part = [IO.Path]::GetFileName($folder); break }
      }
    }
    $long = Join-Path $long $part
  }
  if ($long -ne $Path) { $long }
}

# Whether registry data names one of the install's Cygwin folders. Cygwin puts
# \??\ in front of the path, and its programs do not agree on the slashes.
function Test-OutsideRoot {
  param([string]$Data, [AllowEmptyCollection()][string[]]$Root)
  $path = ($Data -replace '^\\\?\?\\').Replace('/', '\').TrimEnd('\')
  @($Root | Where-Object { $_ -and $_.Replace('/', '\').TrimEnd('\') -eq $path }).Count -gt 0
}

# One line for each difference. The only one allowed is a new value under
# Software\Cygwin\Installations that names this install: cygwin1.dll writes it
# whenever a program from the folder starts, and it cannot be turned off.
function Compare-OutsideState {
  param(
    [Parameter(Mandatory)][hashtable]$Before,
    [Parameter(Mandatory)][hashtable]$After,
    [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$AllowedInstallRoot
  )
  $allowed = 1
  foreach ($name in @($Before.Keys) + @($After.Keys) | Sort-Object -Unique) {
    if (-not $After.ContainsKey($name)) {
      "removed: $name = $($Before[$name])"
    } elseif (-not $Before.ContainsKey($name)) {
      if ($allowed -and $name -match '^reg:HK(CU|LM)\\Software\\Cygwin\\Installations\\[^\\]+$' -and
          $After[$name] -match '^String:(.*)$' -and (Test-OutsideRoot -Data $Matches[1] -Root $AllowedInstallRoot)) {
        $allowed--
        continue
      }
      "added: $name = $($After[$name])"
    } elseif ($Before[$name] -cne $After[$name]) {
      "changed: $name = $($Before[$name]) -> $($After[$name])"
    }
  }
}

# Takes back what an install wrote under Software\Cygwin: only values that name
# its own folder, and only those that were not so before. Gives one line for
# each. It runs while a test is ending, so it reports a problem and never throws.
function Restore-OutsideRegistry {
  param(
    [AllowNull()][hashtable]$Before,
    [AllowEmptyCollection()][string[]]$InstallRoot,
    [string]$CygwinKey = 'Software\Cygwin'
  )
  if ($null -eq $Before -or -not $InstallRoot) { return }
  foreach ($hive in 'HKCU', 'HKLM') {
    try {
      $values = @(Get-OutsideRegistryValue -Key "$hive\$CygwinKey")
    } catch {
      "could not read $hive\${CygwinKey}: $($_.Exception.Message)"
      continue
    }
    foreach ($value in $values) {
      if (-not (Test-OutsideRoot -Data $value.Data -Root $InstallRoot)) { continue }
      $old = $Before[$value.Entry]
      if ($old -ceq "$($value.Kind):$($value.Data)") { continue }
      $base = $null
      $key = $null
      try {
        $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($(if ($hive -eq 'HKLM') { 'LocalMachine' } else { 'CurrentUser' }), 'Registry64')
        $key = $base.OpenSubKey($value.Key, $true)
        if ($null -eq $old) {
          $key.DeleteValue($value.Name)
          "removed $($value.Entry)"
        } elseif ($old -match '^(String|ExpandString):') {
          $kind, $data = $old -split ':', 2
          $key.SetValue($value.Name, $data, $kind)
          "put back $($value.Entry) = $data"
        } else {
          "left $($value.Entry) as it is: it was not text before ($old)"
        }
      } catch {
        "could not restore $($value.Entry): $($_.Exception.Message)"
      } finally {
        if ($key) { $key.Dispose() }
        if ($base) { $base.Dispose() }
      }
    }
  }
}
