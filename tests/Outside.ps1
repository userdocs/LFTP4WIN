#Requires -Version 5.1
<#
.SYNOPSIS
  Records what lies outside an install folder, and says what changed there.

.DESCRIPTION
  Dot-source this file. Test-Install.ps1 takes one snapshot before an install
  and one after it was started and updated, and every difference is a failed check.
  Test-Compat.ps1 uses it to put the registry back.
  tests/Test-Outside.ps1 checks the functions without installing anything.

  A snapshot is a hashtable. The name of an entry says what it is, for example
  "reg:HKCU\Software\Cygwin\setup\rootdir" or "lnk:C:\...\x.lnk", and its text
  is whatever must stay the same.

  Everything is read through .NET and COM. Test-Lock.ps1 gives a waiting test
  60 seconds, and Get-ScheduledTask and a recursive Get-ChildItem took over 10
  of them for each snapshot.
#>

# An empty snapshot. Windows PowerShell's own @{} compares names by the rules of
# a language, so that two different files can count as one.
function New-OutsideTable {
  New-Object System.Collections.Hashtable ([StringComparer]::OrdinalIgnoreCase)
}

# The 64-bit view, which is the one 64-bit Cygwin writes, whatever runs this.
function Open-OutsideHive {
  param([Parameter(Mandatory)][ValidateSet('HKCU', 'HKLM')][string]$Hive)
  $name = if ($Hive -eq 'HKLM') { 'LocalMachine' } else { 'CurrentUser' }
  [Microsoft.Win32.RegistryKey]::OpenBaseKey($name, 'Registry64')
}

# Every value under a registry key and its subkeys. A key that is not there
# gives nothing.
function Get-OutsideRegistryValue {
  param([Parameter(Mandatory)][string]$Key)
  $hive, $path = $Key -split '\\', 2
  $base = Open-OutsideHive -Hive $hive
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
  $state = New-OutsideTable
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
  $state = New-OutsideTable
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
  param([string[]]$Folder, [switch]$Recurse)
  $state = New-OutsideTable
  $todo = New-Object System.Collections.Generic.Stack[IO.DirectoryInfo]
  # GetFolderPath gives an empty string for a folder a machine does not have.
  foreach ($path in $Folder) { if ($path -and [IO.Directory]::Exists($path)) { $todo.Push([IO.DirectoryInfo]$path) } }
  while ($todo.Count) {
    $current = $todo.Pop()
    try { $items = $current.GetFileSystemInfos() } catch [UnauthorizedAccessException], [IO.IOException] { continue }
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
# programs do so all the time. A name can be a path, to look at one of them.
function Get-OutsideProfileState {
  param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][string[]]$Name)
  $state = New-OutsideTable
  foreach ($entry in $Name) {
    $path = Join-Path $Folder $entry
    if ([IO.File]::Exists($path)) {
      $state["profile:$entry"] = Get-OutsideFileText -File $path
    } elseif ([IO.Directory]::Exists($path)) {
      $state["profile:$entry"] = 'folder'
      try { $items = ([IO.DirectoryInfo]$path).GetFileSystemInfos() } catch [UnauthorizedAccessException], [IO.IOException] { continue }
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
      # Where lftp keeps its files when there is no .lftp.
      '.cache\lftp', '.config\lftp', '.local\share\lftp'
    )
  )
  $state = New-OutsideTable
  foreach ($part in $parts) { foreach ($name in $part.Keys) { $state[$name] = $part[$name] } }
  $state
}

# Where a folder really is, with junctions, subst drives and short names such as
# RUNNER~1 followed. cygwin1.dll asks Windows the same question about its own
# folder, and writes the answer to the registry.
function Get-OutsideRealPath {
  param([Parameter(Mandatory)][string]$Path)
  if (-not ('LFTP4WIN.RealPath' -as [type])) {
    Add-Type -Namespace LFTP4WIN -Name RealPath -MemberDefinition @"
[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern Microsoft.Win32.SafeHandles.SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr security, uint mode, uint flags, IntPtr template);
[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern uint GetFinalPathNameByHandleW(Microsoft.Win32.SafeHandles.SafeFileHandle file, System.Text.StringBuilder path, uint size, uint flags);
"@
  }
  # No access asked for, shared with everybody, an existing folder.
  $handle = [LFTP4WIN.RealPath]::CreateFileW($Path, 0, 7, [IntPtr]::Zero, 3, 0x02000000, [IntPtr]::Zero)
  try {
    $text = New-Object Text.StringBuilder 32768
    if ($handle.IsInvalid -or -not [LFTP4WIN.RealPath]::GetFinalPathNameByHandleW($handle, $text, $text.Capacity, 0)) {
      throw "Windows could not say where $Path really is."
    }
    $text.ToString() -replace '^\\\\\?\\UNC\\', '\\' -replace '^\\\\\?\\'
  } finally {
    $handle.Dispose()
  }
}
# Whether registry data names one of the install's Cygwin folders. Cygwin puts
# \??\ in front of the path, and its programs do not agree on the slashes.
function Test-OutsideRoot {
  param([string]$Data, [string[]]$Root)
  $path = ($Data -replace '^\\\?\?\\').Replace('/', '\').TrimEnd('\')
  @($Root | Where-Object { $_ -and $_.Replace('/', '\').TrimEnd('\') -eq $path }).Count -gt 0
}

# One line for each difference. The only one allowed is a new value under
# Software\Cygwin\Installations that names this install: cygwin1.dll writes it
# whenever a program from the folder starts, and it cannot be turned off. It is one
# value for each place the install has been in.
function Compare-OutsideState {
  param(
    [Parameter(Mandatory)][hashtable]$Before,
    [Parameter(Mandatory)][hashtable]$After,
    [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$AllowedInstallRoot,
    [int]$AllowedPlaces = 1
  )
  $allowed = $AllowedPlaces
  $names = @($Before.Keys) + @($After.Keys | Where-Object { -not $Before.ContainsKey($_) })
  foreach ($name in $names | Sort-Object) {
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
  param([hashtable]$Before, [string[]]$InstallRoot, [string]$CygwinKey = 'Software\Cygwin')
  # Without a first snapshot nobody can say what was there.
  if ($null -eq $Before) { return }
  foreach ($hive in 'HKCU', 'HKLM') {
    $base = $null
    try {
      $base = Open-OutsideHive -Hive $hive
      $values = @(Get-OutsideRegistryValue -Key "$hive\$CygwinKey" | Where-Object { Test-OutsideRoot -Data $_.Data -Root $InstallRoot })
      foreach ($value in $values) {
        $old = $Before[$value.Entry]
        if ($old -ceq "$($value.Kind):$($value.Data)") { continue }
        $key = $null
        try {
          $key = $base.OpenSubKey($value.Key, $true)
          if ($null -eq $old) {
            $key.DeleteValue($value.Name)
            "removed $($value.Entry)"
          } else {
            $kind, $data = $old -split ':', 2
            $key.SetValue($value.Name, $data, $kind)
            "put back $($value.Entry) = $data"
          }
        } catch {
          "could not restore $($value.Entry): $($_.Exception.Message)"
        } finally {
          if ($key) { $key.Dispose() }
        }
      }
    } catch {
      "could not read $hive\${CygwinKey}: $($_.Exception.Message)"
    } finally {
      if ($base) { $base.Dispose() }
    }
  }
}
