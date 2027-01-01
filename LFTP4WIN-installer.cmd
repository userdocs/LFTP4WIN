<# :
@echo off

:: Copyright 2023 by userdocs and contributors for LFTP4WIN installer derived from https://github.com/vegardit/cygwin-portable-installer
:: Copyright 2017-2023 by Vegard IT GmbH (https://vegardit.com) and the cygwin-portable-installer contributors.
::
:: LFTP4WIN installer derived from cygwin-portable-installer
:: SPDX-FileCopyrightText: © userdocs and contributors
:: SPDX-FileContributor: userdocs
:: SPDX-License-Identifier: Apache-2.0
::
:: cygwin-portable-installer
:: SPDX-FileCopyrightText: © Vegard IT GmbH (https://vegardit.com) and contributors
:: SPDX-FileContributor: Sebastian Thomschke, Vegard IT GmbH
:: SPDX-License-Identifier: Apache-2.0

:: ABOUT
:: =====
:: LFTP4WIN installer
::
:: A heavily modified and re-targeted version of this project https://github.com/vegardit/cygwin-portable-installer
:: Original code has been 1: removed where not relevant 2: Modified to work with LFTP4WIN CORE 3: Unmodified where applicable.
:: It installs a portable Cygwin installation to be used specifically with the https://github.com/userdocs/LFTP4WIN-CORE skeleton.
:: The LFTP4WIN-CORE is applied to the Cygwin installation with minimal modification to the Cygwin environment or core files.
:: This provides a a fully functional Cygwin portable platform for use with the LFTP4WIN project.
:: Environment customization is no longer designed to be fully self contained and is partially provided via the LFTP4WIN-CORE
:: There are still some critical configuration options available below for the installation.

:: HOW THIS FILE WORKS
:: ===================
:: It is a batch file and a PowerShell script at once. cmd runs this first part, which holds the settings and starts
:: PowerShell. PowerShell takes this part for a comment and runs the rest. It works with the Windows PowerShell 5.1
:: that is part of Windows, and with PowerShell 7 where 5.1 is gone.
::
:: If started with "--debug" as its first word it shows every command it runs.

setlocal enableextensions disabledelayedexpansion
set "LFTP4WIN_DEBUG="
:: Only the first word, and only inside quotes: the name of a file dropped on this one could be a command otherwise.
if /i "%~1"=="--debug" set "LFTP4WIN_DEBUG=yes"

:: ============================================================================================================
:: CONFIG CUSTOMIZATION START
:: ============================================================================================================

:: You can customize the following variables to your needs before running the batch file:

:: set proxy if required (unfortunately Cygwin setup.exe does not have commandline options to specify proxy user credentials)
set PROXY_HOST=
set PROXY_PORT=8080

:: Set to 'yes' to open Cygwin's package manager during the installation, to add packages or to pick another version than the current one.
set CYGWIN_PACKET_MANAGER=

:: Select the packages to be installed automatically - required packages for LFTP4WIN:bsdtar,bash-completion,curl,lftp,ssh-pageant,openssh,procps-ng
set CYGWIN_PACKAGES=wget,ca-certificates,gnupg,bsdtar,bash-completion,curl,lftp,ssh-pageant,openssh,openssl,sshpass,procps-ng

:: Install the LFTP4WIN Skeleton files to use lftp via WinSCP and Conemu. Installs Conemu, kitty, WinSCP, notepad++ and makes a few minor modifications to the default cygin installation.
set INSTALL_LFTP4WIN_CORE=yes

:: The LFTP4WIN-CORE zip archive to install. Set LFTP4WIN_CORE_URL in the environment before running to install another branch, a commit or a local file:/// archive. The updater always takes master.
if not defined LFTP4WIN_CORE_URL set LFTP4WIN_CORE_URL=https://github.com/userdocs/LFTP4WIN-CORE/archive/master.zip

:: change the URL to the closest mirror https://cygwin.com/mirrors.html
set CYGWIN_MIRROR=https://www.mirrorservice.org/sites/sourceware.org/pub/cygwin/

:: if set to 'yes' the local package cache created by cygwin setup will be deleted after the installation. The updater always deletes it.
set DELETE_CYGWIN_PACKAGE_CACHE=yes

:: ============================================================================================================
:: CONFIG CUSTOMIZATION END
:: ============================================================================================================

set "LFTP4WIN_SELF=%~f0"

:: Windows PowerShell cannot load its own modules when PowerShell 7 started this file and left this set.
set "PSModulePath="

:: By full path, so that a program of that name in this folder is never run in its place.
set "LFTP4WIN_POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%LFTP4WIN_POWERSHELL%" set "LFTP4WIN_POWERSHELL=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not exist "%LFTP4WIN_POWERSHELL%" set "LFTP4WIN_POWERSHELL=%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe"

:: One block, so that cmd has read all it needs before anything is installed. No "call" in it: that would run a file
:: named set.cmd or exit.cmd in this folder in place of the command.
:: Set LFTP4WIN_UNATTENDED in the environment to skip the closing pause, for automated runs with no console.
setlocal enabledelayedexpansion
(
  if exist "!LFTP4WIN_POWERSHELL!" (
    "!LFTP4WIN_POWERSHELL!" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create([IO.File]::ReadAllText($env:LFTP4WIN_SELF)))"
  ) else (
    echo PowerShell was not found. Install PowerShell 7 from https://aka.ms/powershell and start this file again.
    "!SystemRoot!\System32\cmd.exe" /d /c exit 1
  )
  set "LFTP4WIN_EXIT=!errorlevel!"
  if not defined LFTP4WIN_UNATTENDED "!SystemRoot!\System32\timeout.exe" /T 60
  exit /b !LFTP4WIN_EXIT!
)
#>

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Write-Title {
  param([string]$Text)
  $line = '#' * 59
  Write-Host "`n$line`n# $Text`n$line`n"
}

# Gives the address a server sends us on to, which must be HTTPS like the one before.
function Get-NextAddress {
  param([Uri]$From, [string]$Location)
  if (-not $Location) { throw "$From leads nowhere." }
  $next = New-Object Uri $From, $Location
  if ($next.Scheme -ne 'https') { throw "$From leads to $next, which is not an HTTPS address." }
  $next
}

function New-WebClient {
  Add-Type -AssemblyName System.Net.Http
  $handler = New-Object Net.Http.HttpClientHandler
  # Windows PowerShell would follow a redirect from HTTPS to HTTP.
  $handler.AllowAutoRedirect = $false
  if ($env:PROXY_HOST) { $handler.Proxy = New-Object Net.WebProxy "http://${env:PROXY_HOST}:$env:PROXY_PORT" }
  # TLS 1.2, and 1.3 where Windows has it: from Windows 11 and Server 2022.
  $tls = 3072
  if ([Environment]::OSVersion.Version.Build -ge 20348) { $tls += 12288 }
  if ($PSVersionTable.PSVersion.Major -gt 5) { $handler.SslProtocols = $tls } else { [Net.ServicePointManager]::SecurityProtocol = $tls }
  $client = New-Object Net.Http.HttpClient $handler
  $client.Timeout = [TimeSpan]::FromSeconds(60)
  $client.DefaultRequestHeaders.UserAgent.ParseAdd('LFTP4WIN-installer')
  $client
}

function Receive-File {
  param([Uri]$Uri, [string]$Destination)
  $client = New-WebClient
  try {
    for ($step = 0; $step -le 5; $step++) {
      $response = $client.GetAsync($Uri, [Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
      $status = [int]$response.StatusCode
      if ($status -notin 301, 302, 303, 307, 308) { break }
      $Uri = Get-NextAddress -From $Uri -Location "$($response.Headers.Location)"
      $response.Dispose()
    }
    if ($status -ne 200) { throw "$Uri answers with $status $($response.ReasonPhrase)." }
    $target = [IO.File]::Create($Destination)
    try {
      $copy = $response.Content.CopyToAsync($target)
      $before = -1
      while (-not $copy.Wait(60000)) {
        if ($target.Position -eq $before) { throw "$Uri stopped sending." }
        $before = $target.Position
      }
    } finally {
      $target.Dispose()
    }
  } finally {
    $client.Dispose()
  }
}

# Puts what an HTTPS address holds into a file, or leaves no file and fails.
function Save-Download {
  param([Uri]$Uri, [string]$Destination, [switch]$AllowFile)
  Write-Host "Downloading $Uri"
  [IO.File]::Delete($Destination)
  if ($AllowFile -and $Uri.IsFile) {
    [IO.File]::Copy($Uri.LocalPath, $Destination)
    return
  }
  if ($Uri.Scheme -ne 'https') { throw "$Uri is not an HTTPS address." }
  for ($attempt = 1; $attempt -le 3; $attempt++) {
    try {
      Receive-File -Uri $Uri -Destination $Destination
      return
    } catch {
      [IO.File]::Delete($Destination)
      if ($attempt -eq 3) { throw }
      Write-Host "  $($_.Exception.GetBaseException().Message) Trying again."
      Start-Sleep -Seconds 2
    }
  }
}

# Whether a file has a signature, in the OpenPGP format of gpg, made with the key that signs Cygwin's setup.
function Test-CygwinSignature {
  param([IO.Stream]$File, [byte[]]$Signature)
  # Cygwin <cygwin@cygwin.com>, RSA, 2020-02-27, 56405CF6FCC81574682A5D561A698DE9E2E56300
  # From https://cygwin.com/key/pubring.asc
  $key = New-Object Security.Cryptography.RSAParameters
  $key.Exponent = 1, 0, 1
  $key.Modulus = [Convert]::FromBase64String(@"
1EPH90fI99GAHdLMcmb75ih2F20MfNDqvrJaQ7Id0S/ot+kxB0lU0VSpdC3MjEhay/XMiASaVT5enNv/3+h8FYpPke0YtTz8x6rU
DD3pK7gBj+xIEZwY+WbPCLJnmdPbR+ny6CKM5byINmbZFV52J12SH/mxWtZNgEJvxDE84/TVXSnDCyrMK2xDB4BQIQeB1NlB/NMe
YFxOZQ7c58/t7XgxdrtEmHt5PepptPK1H6wh/Mc0styoRmVu5Bg138S+AscjtyqK1qxd9XfIdLANLi3n7ZNEqvmDN7jvE2DZgL1/
2Jr73EHMiBCJ9hsp4tU2bwiePUdBRfuEO43he2qpSQjWheuthey9if8MtkrEWpzEObrtlQofiZWfV9NttnKd1H+s5wSX7c5JAkSz
Viw3BrC/bah8qLn5X1C98Cmm3BcFV3m5LK5NTc9s8eoagkpT8c5NoD9Ez18M/LsMqNEkDqfa9WV+ugi+BFoqrz3SOA5NWJyZOZAx
yhRYFmBmY47KbbOAVsA4KYpB43M4HCmNzxgfDkQoRAzn1wlO/q64EbmPoykuO/yAHF7Pnb8RGrvcAg5XBNVPT9kGXMN2OHw+0fGD
HhzTIRuyOd7k6yBmRleOIMn9WZUayOBCt49wBMB7j7M1rFeI6YAZV4tUgQslOreYA4xzUQpsb6XZ6exuqVM=
"@)
  $rsa = [Security.Cryptography.RSA]::Create()
  $rsa.ImportParameters($key)

  # The file can have more than one, one after the other: https://www.rfc-editor.org/rfc/rfc9580#section-4.2
  $at = 0
  while ($at + 3 -lt $Signature.Length) {
    $head = $Signature[$at]
    if ($head -band 0x40) {
      $tag = $head -band 0x3F
      $length = [int]$Signature[$at + 1]
      $at += 2
      if ($length -gt 191) {
        if ($length -gt 223) { return $false }
        $length = ($length - 192) * 256 + $Signature[$at] + 192
        $at += 1
      }
    } else {
      $tag = ($head -shr 2) -band 0x0F
      $length = [int]$Signature[$at + 1]
      $at += 2
      if (($head -band 3) -eq 1) {
        $length = $length * 256 + $Signature[$at]
        $at += 1
      } elseif ($head -band 3) {
        return $false
      }
    }
    if ($length -lt 10 -or $at + $length -gt $Signature.Length) { return $false }
    $packet = [byte[]]$Signature[$at..($at + $length - 1)]
    $at += $length

    # A signature, version 4, of a file, with RSA: https://www.rfc-editor.org/rfc/rfc9580#section-5.2.3
    if ($tag -ne 2 -or $packet[0] -ne 4 -or $packet[1] -ne 0 -or $packet[2] -ne 1) { continue }
    $hashName = switch ($packet[3]) { 8 { 'SHA256' } 9 { 'SHA384' } 10 { 'SHA512' } }
    if (-not $hashName) { continue }
    $signedEnd = 6 + 256 * $packet[4] + $packet[5]
    $numberAt = $signedEnd + 2 + 256 * $packet[$signedEnd] + $packet[$signedEnd + 1] + 2
    $bits = 256 * $packet[$numberAt] + $packet[$numberAt + 1]
    $number = [byte[]]@($packet | Select-Object -Skip ($numberAt + 2))
    if ($number.Length -ne [Math]::Ceiling($bits / 8) -or $number.Length -gt $key.Modulus.Length) { continue }
    $number = [byte[]](@(0) * ($key.Modulus.Length - $number.Length) + $number)

    # What is signed is the file, then the start of the packet, then how long that start is.
    $signed = New-Object IO.MemoryStream
    $File.Position = 0
    $File.CopyTo($signed)
    $signed.Write($packet, 0, $signedEnd)
    $signed.Write([byte[]](4, 255, 0, 0, ($signedEnd -shr 8), ($signedEnd -band 255)), 0, 6)
    $signed.Position = 0
    $hash = [Security.Cryptography.HashAlgorithm]::Create($hashName).ComputeHash($signed)
    if ($rsa.VerifyHash($hash, $number, $hashName, [Security.Cryptography.RSASignaturePadding]::Pkcs1)) { return $true }
  }
  $false
}

# Gives Cygwin's setup program as an open file. Nobody can change it until it is closed.
function Get-CygwinSetup {
  param([string]$Folder)
  $file = Join-Path $Folder 'setup-x86_64.exe'
  Save-Download -Uri 'https://cygwin.com/setup-x86_64.exe' -Destination $file
  Save-Download -Uri 'https://cygwin.com/setup-x86_64.exe.sig' -Destination "$file.sig"
  $setup = [IO.File]::Open($file, 'Open', 'Read', 'Read')
  $good = $false
  try {
    $good = Test-CygwinSignature -File $setup -Signature ([IO.File]::ReadAllBytes("$file.sig"))
  } finally {
    [IO.File]::Delete("$file.sig")
    if (-not $good) {
      $setup.Dispose()
      [IO.File]::Delete($file)
    }
  }
  if (-not $good) {
    throw "Cygwin's setup program is not signed with the key this installer knows, so it was not run. Get the newest installer from https://github.com/userdocs/LFTP4WIN and try again."
  }
  Write-Host "  Signed by Cygwin."
  $setup
}

# Gives the one folder that every name in the zip is in. Fails when a name could end up anywhere else.
function Get-CoreFolder {
  param([string[]]$Name)
  $top = "$($Name | Select-Object -First 1)".Split('/')[0]
  if ($top -notmatch '^\w[\w.-]*$') { throw 'The skeleton is not in a folder of its own.' }
  foreach ($item in $Name) {
    if (-not $item.StartsWith("$top/", [StringComparison]::Ordinal)) { throw "The skeleton has more than one folder at its top: $item" }
    # What Windows does not allow, a backslash and a drive among them, and a name of only dots.
    if ($item -match '[\x00-\x1F\\:*?"<>|]' -or $item -match '/\.[. ]*(/|$)') { throw "The skeleton has a name that is not allowed: $item" }
  }
  if (-not ($Name -clike "$top/system/*")) { throw "The skeleton has no folder named system." }
  $top
}

# Looks at the zip before anything is installed.
function Assert-CoreArchive {
  param([IO.Stream]$Archive)
  Add-Type -AssemblyName System.IO.Compression
  try {
    $zip = New-Object IO.Compression.ZipArchive $Archive, 'Read', $true
    $entries = @($zip.Entries)
  } catch {
    throw 'The download of the skeleton is not a zip, or not all of it.'
  }
  $null = Get-CoreFolder -Name $entries.FullName
  foreach ($entry in $entries) {
    # The kind of file as Unix has it: 0xA is a link. .NET before 4.7.2 cannot tell, but Expand-Core looks again.
    if ((($entry.ExternalAttributes -shr 28) -band 0xF) -eq 0xA) { throw "The skeleton has a link in it: $($entry.FullName)" }
  }
}

# Gives the skeleton as an open file. Nobody can change it until it is closed.
function Get-CoreArchive {
  param([Uri]$Uri, [string]$Folder)
  $file = Join-Path $Folder 'lftp4win_core.zip'
  Save-Download -Uri $Uri -Destination $file -AllowFile
  $archive = [IO.File]::Open($file, 'Open', 'Read', 'Read')
  try {
    Assert-CoreArchive -Archive $archive
  } catch {
    $archive.Dispose()
    throw
  }
  $archive
}

# Runs a program and waits for it. With -PassOutput, gives what it wrote.
function Invoke-Program {
  param([string]$FilePath, [string[]]$Argument, [switch]$PassOutput)
  $start = New-Object Diagnostics.ProcessStartInfo
  $start.FileName = $FilePath
  # Every word in quotes, with the quotes and the last backslashes in it doubled as Windows programs expect.
  $start.Arguments = ($Argument | ForEach-Object { '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"' }) -join ' '
  $start.UseShellExecute = $false
  $start.WorkingDirectory = $env:LFTP4WIN_BASE
  if ($PassOutput) {
    $start.RedirectStandardOutput = $true
    $start.StandardOutputEncoding = New-Object Text.UTF8Encoding $false
  }
  $process = [Diagnostics.Process]::Start($start)
  if ($PassOutput) { $process.StandardOutput.ReadToEnd() }
  $process.WaitForExit()
  if ($process.ExitCode -ne 0) {
    $failure = New-Object Exception "$(Split-Path $FilePath -Leaf) failed with exit code $($process.ExitCode)."
    $failure.Data['ExitCode'] = $process.ExitCode
    throw $failure
  }
}

function Write-TextFile {
  param([string]$Path, [string]$Text, [string]$NewLine)
  [IO.File]::WriteAllText($Path, (($Text -replace '\r?\n', $NewLine) + $NewLine), (New-Object Text.UTF8Encoding $false))
}

function Install-Cygwin {
  param([IO.FileStream]$Setup, [string]$Root)
  # The options: https://cygwin.com/faq/faq.html#faq.setup.cli
  $argument = @(
    '--no-admin'
    '--site', $env:CYGWIN_MIRROR
    '--root', $Root
    '--local-package-dir', "$Root\.pkg-cache"
    '--no-shortcuts'
    '--no-desktop'
    '--delete-orphans'
    '--upgrade-also'
    '--no-replaceonreboot'
    '--no-write-registry'
    '--quiet-mode'
    '--packages', $env:CYGWIN_PACKAGES
  )
  if ($env:CYGWIN_PACKET_MANAGER -in 'yes', '--package-manager') { $argument += '--package-manager' }
  if ($env:PROXY_HOST) { $argument += '--proxy', "${env:PROXY_HOST}:$env:PROXY_PORT" }
  Invoke-Program -FilePath $Setup.Name -Argument $argument
}

# Writes the files that Cygwin reads when it starts.
function Set-CygwinConfig {
  param([string]$Root, [string]$HomeFolder)
  Write-TextFile -Path "$Root\etc\fstab" -NewLine "`n" -Text @'
# The mount table of LFTP4WIN, the same in every install and put back at each start. It
# names no folder, so that the install can be moved. With noacl, Cygwin leaves the
# permissions to Windows. In /tmp it does not, because programs want to lock others out there.
/ / ntfs override,bind,binary,noacl 0 0
/bin /usr/bin ntfs override,bind,binary,noacl 0 0
/lib /usr/lib ntfs override,bind,binary,noacl 0 0
/tmp /tmp ntfs override,bind,binary,acl 0 0
none /cygdrive cygdrive binary,noacl,posix=0,sparse,user 0 0
'@
  # Each start writes this file again, in case the folder was moved: see Get-PortableInitText.
  # In it %_ is a space and %% a percent sign, and a # starts a comment wherever it is.
  $path = $HomeFolder.Replace('\', '/')
  if ($path[1] -eq ':') { $path = '/cygdrive/' + $path.Substring(0, 1).ToLowerInvariant() + $path.Substring(2) }
  $path = if ($path.Contains('#')) { 'env' } else { $path.Replace('%', '%%').Replace(' ', '%_') }
  Write-TextFile -Path "$Root\etc\nsswitch.conf" -NewLine "`n" -Text (@'
# Written by LFTP4WIN at each start. Cygwin takes the user and group from
# Windows, and the home folder is the one of this install.
passwd: db
group: db
db_home: {HOME}
db_shell: /bin/bash
'@.Replace('{HOME}', $path))
  # Fix a symlink bug in Cygwin.
  Invoke-Program -FilePath "$Root\bin\ln.exe" -Argument '-fsn', '../usr/share/terminfo', '/lib/terminfo'
}

# Unpacks the skeleton over the install, without what is there for GitHub only.
function Expand-Core {
  param([IO.FileStream]$Archive, [string]$Root, [string]$Destination)
  $bsdtar = "$Root\bin\bsdtar.exe"
  # Again, as the program that unpacks it sees it. That one may read the zip another way.
  $list = { param($Option) @((Invoke-Program -FilePath $bsdtar -Argument $Option, $Archive.Name -PassOutput) -split '\r?\n' -ne '') }
  $top = Get-CoreFolder -Name (& $list '-tf')
  $other = @(& $list '-tvf') -notmatch '^[-d]'
  if ($other) { throw "The skeleton has something in it that is no file and no folder: $($other[0])" }
  $argument = @('-xmf', $Archive.Name, '--strip-components=1')
  # The mount table is there already, and an older skeleton has another one.
  foreach ($name in '.gitattributes', 'README.md', 'LICENSE.txt', 'docs', 'system/etc/fstab') { $argument += '--exclude', "$top/$name" }
  Invoke-Program -FilePath $bsdtar -Argument ($argument + '-C', $Destination)
  [IO.File]::WriteAllText("$Root\.core-installed", '')
}

function Reset-Permission {
  param([string]$Root, [string]$Tmp = "$Root\tmp")
  # Cygwin's setup gives every file permissions of its own. Here they all become those of the folder again.
  # icacls goes through links, whatever its switches, and they can lead out of the install. So a folder is done
  # item by item when there is a link in it, or a part that cannot be looked into yet. What is in tmp keeps its
  # permissions, because programs lock others out there.
  $ErrorActionPreference = 'Continue'
  $icacls = "$env:SystemRoot\System32\icacls.exe"
  $link = [IO.FileAttributes]::ReparsePoint
  $skip = New-Object Collections.ArrayList
  $null = $skip.Add("$Tmp\")
  $unread = New-Object Collections.ArrayList
  $folders = New-Object Collections.Stack
  $folders.Push($Root)
  while ($folders.Count) {
    $folder = $folders.Pop()
    try { $items = (New-Object IO.DirectoryInfo $folder).GetFileSystemInfos() } catch { $null = $skip.Add("$folder\"); $null = $unread.Add("$folder\"); continue }
    foreach ($item in $items) {
      if ($item.Attributes -band $link) { $null = $skip.Add("$($item.FullName)\") }
      elseif ($item -is [IO.DirectoryInfo]) { $folders.Push($item.FullName) }
    }
  }
  $done = $true
  $folders.Push($Root)
  while ($folders.Count) {
    $folder = $folders.Pop()
    & $icacls $folder /reset /c /q > $null 2>&1
    if ($LASTEXITCODE) { $done = $false }
    if ($folder -eq $Tmp) { continue }
    try { $items = (New-Object IO.DirectoryInfo $folder).GetFileSystemInfos() } catch { $done = $false; continue }
    foreach ($item in $items) {
      if ($item.Attributes -band $link) { continue }
      $path = $item.FullName
      $tree = @()
      if ($item -is [IO.DirectoryInfo]) {
        if ($skip | Where-Object { $_.StartsWith("$path\", 'OrdinalIgnoreCase') }) { $folders.Push($path); continue }
        if ($unread | Where-Object { $path.StartsWith($_, 'OrdinalIgnoreCase') }) { $folders.Push($path); continue }
        $tree = @('/t')
      }
      & $icacls $path /reset @tree /c /q > $null 2>&1
      if ($LASTEXITCODE) { $done = $false }
    }
  }
  $done
}

# The updater checks Cygwin's setup and resets permissions too, with the functions above. They are copied to its end,
# where cmd never gets to.
function Get-UpdaterText {
  $check = @'
# POWERSHELL PART
$ErrorActionPreference = 'Stop'
function Test-CygwinSignature {{CHECK}}
function Reset-Permission {{RESET}}
if ($env:LFTP4WIN_RESET) { exit [int](-not (Reset-Permission -Root $env:LFTP4WIN_RESET)) }
$setup = [IO.File]::OpenRead($env:LFTP4WIN_SETUP)
$good = Test-CygwinSignature -File $setup -Signature ([IO.File]::ReadAllBytes("${env:LFTP4WIN_SETUP}.sig"))
$setup.Dispose()
# 1 is any other error
exit $(if ($good) { 0 } else { 2 })
'@.Replace('{CHECK}', ${function:Test-CygwinSignature}).Replace('{RESET}', ${function:Reset-Permission})
  @'
@echo off
setlocal enabledelayedexpansion
title LFTP4WIN Updater
REM A variable with this name would hide the exit code of every program
set "ERRORLEVEL="

REM =====================================================
REM LFTP4WIN Portable Update Utility
REM Version: 2.0
REM =====================================================

REM Define constants and environment variables
set "LFTP4WIN_BASE=%~dp0"
set "LFTP4WIN_ROOT=%~dp0system"
set "INSTALL_TEMP=%~dp0system\tmp"

set "CYGWIN_SETUP_EXE=setup-x86_64.exe"
set "CORE_UPDATE=no"
set "PATH=%LFTP4WIN_ROOT%\bin"
set "HOME=%LFTP4WIN_BASE%home"
REM What is set in Windows does not steer the programs in here
for %%v in (XDG_CACHE_HOME XDG_CONFIG_DIRS XDG_CONFIG_HOME XDG_DATA_DIRS XDG_DATA_HOME XDG_RUNTIME_DIR XDG_STATE_HOME LFTP_HOME CURL_HOME BASH_ENV ENV CHERE_INVOKING) do set "%%v="
set "CYGWIN=winsymlinks:sys"
set "SHELL=/bin/bash"

REM Download configuration
set "CURL_TIMEOUT=60"
set "MAX_RETRIES=3"

REM Validate environment before starting
call :validate_environment || goto :fail

REM Ensure required directories exist
if not exist "%INSTALL_TEMP%" (
    echo Creating temporary directory: "%INSTALL_TEMP%"
    mkdir "%INSTALL_TEMP%" || (
        echo Error: Failed to create temporary directory
        goto :fail
    )
)

REM Set download URLs as variables for easier maintenance
set "CYGWIN_URL=https://cygwin.com/setup-x86_64.exe"
set "CYGWIN_MIRROR_PRIMARY=https://www.mirrorservice.org/sites/sourceware.org/pub/cygwin/"
set "CYGWIN_MIRROR_FALLBACK=https://mirrors.kernel.org/sourceware/cygwin/"
set "CORE_REQS_URL=https://raw.githubusercontent.com/userdocs/LFTP4WIN-CORE/master/system/.core-update-requirements"
set "INSTALLER_URL=https://raw.githubusercontent.com/userdocs/LFTP4WIN/master/LFTP4WIN-installer.cmd"

echo =====================================================
echo           LFTP4WIN Portable Update Utility
echo =====================================================
echo.
set /p "REPLY=Update Cygwin? [y/n] (default is [y]): " || set "REPLY=y"
echo.

set "PACKETMANAGER="
if /i "%REPLY%"=="y" (
    set /p "PACKETMANAGER=Open Cygwin package manager? [y/n] (default is [n]): " || set "PACKETMANAGER=n"
    echo.
    if /i "!PACKETMANAGER!"=="y" (
        set "PACKETMANAGER=--package-manager"
    ) else (
        set "PACKETMANAGER="
    )
)

REM Only where LFTP4WIN-CORE is installed
set "SKIPCORE=y"
if exist "%LFTP4WIN_ROOT%\.core-installed" (
    set /p "SKIPCORE=Skip downloading core files? [y/n] (default is [y]): " || set "SKIPCORE=y"
    echo.
)

if /i "%REPLY%"=="y" (
    echo =====================================================
    echo Updating Cygwin for LFTP4WIN Portable
    echo =====================================================
    echo.
    echo Downloading required files...

    REM Download Cygwin Setup with retry logic
    call :download_with_retry "%CYGWIN_URL%" "%INSTALL_TEMP%\%CYGWIN_SETUP_EXE%" "Cygwin Setup" || goto :fail
    call :download_with_retry "%CYGWIN_URL%.sig" "%INSTALL_TEMP%\%CYGWIN_SETUP_EXE%.sig" "Cygwin Setup signature" || goto :fail
    call :check_signature || goto :fail

    REM Download core requirements with retry logic
    call :download_with_retry "%CORE_REQS_URL%" "%INSTALL_TEMP%\.core-update-requirements" "Core requirements" || goto :fail

    REM Read core update requirements
    if exist "%INSTALL_TEMP%\.core-update-requirements" (
        set /p C_U_R=<"%INSTALL_TEMP%\.core-update-requirements"
    ) else (
        echo Error: Core update requirements file not found.
        goto :fail
    )

    echo.
    echo Running Cygwin update...
    echo This may take a while, please be patient.

    REM Try primary mirror first, fallback to secondary if needed
    call :run_cygwin_update "%CYGWIN_MIRROR_PRIMARY%" || (
        echo Primary mirror failed, trying fallback mirror...
        call :run_cygwin_update "%CYGWIN_MIRROR_FALLBACK%" || goto :fail
    )

    echo Cleaning up temporary files...
    call :cleanup_files
    call :reset_permissions
)

if /i "%SKIPCORE%"=="n" (
    echo.
    echo =====================================================
    echo Downloading and updating core files...
    echo =====================================================

    REM Download latest installer script with retry logic
    call :download_with_retry "%INSTALLER_URL%" "%LFTP4WIN_BASE%\LFTP4WIN-installer.cmd" "Installer script" || goto :fail

    echo Running portable initialization...
    set CORE_UPDATE=yes
    if exist "%LFTP4WIN_ROOT%\portable-init.sh" (
        echo Executing portable-init.sh...
        "%LFTP4WIN_ROOT%\bin\bash" -li "%LFTP4WIN_ROOT%\portable-init.sh" || (
            echo Warning: portable-init.sh execution failed
        )
    ) else (
        echo Warning: portable-init.sh not found, skipping initialization.
    )
)

echo.
echo =====================================================
echo LFTP4WIN Portable update completed successfully!
echo =====================================================
echo.
pause
exit /b 0

:fail
echo.
echo =====================================================
echo            LFTP4WIN Portable update FAILED!
echo =====================================================
echo Please check the error messages above for details.
echo.
pause
exit /b 1

REM =====================================================
REM Helper Functions
REM =====================================================

:validate_environment
    echo Validating environment...

    REM Check if LFTP4WIN_ROOT directory exists
    if not exist "%LFTP4WIN_ROOT%" (
        echo Error: LFTP4WIN system directory not found: "%LFTP4WIN_ROOT%"
        exit /b 1
    )

    REM Check for curl executable
    if not exist "%LFTP4WIN_ROOT%\bin\curl.exe" (
        echo Error: curl.exe not found in "%LFTP4WIN_ROOT%\bin"
        echo Please ensure LFTP4WIN is properly installed.
        exit /b 1
    )

    echo Environment validation successful.
    exit /b 0

:download_with_retry
    set "url=%~1"
    set "output=%~2"
    set "description=%~3"
    set "retry_count=0"

    :retry_download
    if !retry_count! geq %MAX_RETRIES% (
        echo Error: Failed to download !description! after %MAX_RETRIES% attempts.
        exit /b 1
    )

    set /a retry_count+=1
    echo Downloading !description! (attempt !retry_count!/%MAX_RETRIES%)...

    "%LFTP4WIN_ROOT%\bin\curl.exe" -q -fsSL --proto =https --tlsv1.2 --connect-timeout %CURL_TIMEOUT% --max-time 300 "!url!" -o "!output!" && (
        echo Successfully downloaded !description!
        exit /b 0
    ) || (
        echo Download attempt !retry_count! failed for !description!
        if !retry_count! lss %MAX_RETRIES% (
            echo Retrying in 2 seconds...
            "%SystemRoot%\System32\timeout.exe" /t 2 /nobreak >nul
        )
        goto :retry_download
    )

REM Cygwin Setup is run only when it is signed with Cygwin's own key.
REM PowerShell does the check, with the script at the end of this file.
:check_signature
    set "LFTP4WIN_UPDATER=%~f0"
    set "LFTP4WIN_SETUP=%INSTALL_TEMP%\%CYGWIN_SETUP_EXE%"
    set "LFTP4WIN_RESET="
    set "PSModulePath="
    set "LFTP4WIN_POWERSHELL=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
    if not exist "%LFTP4WIN_POWERSHELL%" set "LFTP4WIN_POWERSHELL=%ProgramFiles%\PowerShell\7\pwsh.exe"
    if not exist "%LFTP4WIN_POWERSHELL%" set "LFTP4WIN_POWERSHELL=%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe"
    if not exist "%LFTP4WIN_POWERSHELL%" (
        del /q "%LFTP4WIN_SETUP%" "%LFTP4WIN_SETUP%.sig" 2>nul
        echo Error: PowerShell was not found, so the signature of Cygwin Setup could not be checked and it was not run.
        echo Install PowerShell 7 from https://aka.ms/powershell and start this file again.
        exit /b 1
    )

    "%LFTP4WIN_POWERSHELL%" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create(([IO.File]::ReadAllText($env:LFTP4WIN_UPDATER) -split '# POWERSHELL PART\r?\n')[-1]))"
    set "SIGNED=%errorlevel%"
    if not "%SIGNED%"=="0" del /q "%LFTP4WIN_SETUP%" "%LFTP4WIN_SETUP%.sig" 2>nul
    if "%SIGNED%"=="2" (
        echo Error: Cygwin Setup is not signed with the key this updater knows, so it was not run.
        echo Get the newest installer from https://github.com/userdocs/LFTP4WIN and run it in this folder.
        exit /b 1
    )
    if not "%SIGNED%"=="0" (
        echo Error: the signature of Cygwin Setup could not be checked, so it was not run. Try again later.
        exit /b 1
    )
    del /q "%LFTP4WIN_SETUP%.sig" 2>nul
    echo Cygwin Setup is signed by Cygwin.
    exit /b 0

:run_cygwin_update
    set "mirror_url=%~1"

    "%INSTALL_TEMP%\%CYGWIN_SETUP_EXE%" --no-admin ^
    --site "!mirror_url!" ^
    --root "%LFTP4WIN_ROOT%" ^
    --local-package-dir "%LFTP4WIN_ROOT%\.pkg-cache" ^
    --no-shortcuts ^
    --no-desktop ^
    --delete-orphans ^
    --upgrade-also ^
    --no-replaceonreboot ^
    --no-write-registry ^
    --quiet-mode ^
    --packages !C_U_R! %PACKETMANAGER%

    exit /b %errorlevel%

:cleanup_files
    echo Removing temporary files and cache...

    if exist "%LFTP4WIN_ROOT%\.pkg-cache" (
        echo Removing package cache...
        rd /s /q "%LFTP4WIN_ROOT%\.pkg-cache" 2>nul
    )

    if exist "%INSTALL_TEMP%\%CYGWIN_SETUP_EXE%" (
        del /q "%INSTALL_TEMP%\%CYGWIN_SETUP_EXE%" 2>nul
    )

    REM Remove Cygwin default files that we don't need
    if exist "%LFTP4WIN_ROOT%\Cygwin.bat" del /q "%LFTP4WIN_ROOT%\Cygwin.bat" 2>nul
    if exist "%LFTP4WIN_ROOT%\Cygwin.ico" del /q "%LFTP4WIN_ROOT%\Cygwin.ico" 2>nul
    if exist "%LFTP4WIN_ROOT%\Cygwin-Terminal.ico" del /q "%LFTP4WIN_ROOT%\Cygwin-Terminal.ico" 2>nul

    echo Cleanup completed.
    exit /b 0

REM Cygwin Setup gives every file permissions of its own. With the skeleton, the next start resets them.
:reset_permissions
    if exist "%LFTP4WIN_ROOT%\.core-cleanup" exit /b 0
    echo Resetting the permissions of the files, which takes some seconds...
    set "LFTP4WIN_RESET=%LFTP4WIN_ROOT%"
    "%LFTP4WIN_POWERSHELL%" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create(([IO.File]::ReadAllText($env:LFTP4WIN_UPDATER) -split '# POWERSHELL PART\r?\n')[-1]))" || echo Warning: not every permission could be reset.
    set "LFTP4WIN_RESET="
    exit /b 0

{CHECK}
'@.Replace('{CHECK}', $check)
}

function Get-PortableInitText {
  param([bool]$Core)
  $update = @'
lftp4win_core=$(cygpath -m "$LFTP4WIN_ROOT/../")
#
if [[ -f /.core-installed && $CORE_UPDATE = 'yes' ]]; then
    echo "*******************************************************************************"
    echo "* Updating LFTP4WIN CORE"
    echo "*******************************************************************************"
    lftp4win_core_url="https://github.com/userdocs/LFTP4WIN-CORE/archive/master.zip"
    echo -e "\nDownload URL=$lftp4win_core_url"
    # -q: not the settings in ~/.curlrc, which turn the check of certificates off
    if curl -q -fsSL --proto =https --tlsv1.2 -o /tmp/lftp4win_core.zip "$lftp4win_core_url"; then
        bsdtar -X '/.core-update-excludes' -xmf /tmp/lftp4win_core.zip --strip-components=1 -C "$lftp4win_core"
        [[ -d /applications ]] && touch /.core-installed
    else
        echo "LFTP4WIN CORE could not be downloaded. Nothing was changed."
    fi
    rm -f /tmp/lftp4win_core.zip
fi
#
source "/.core-cleanup"
#

'@
  if (-not $Core) { $update = '' }
  # The lines that say where the home folder is are in .core-cleanup too, for installs with an older portable-init.sh.
  @'
#!/usr/bin/env bash
#
unset HISTFILE
#
## Create required directories
#
mkdir -p ~/bin
#
## Adjust the Cygwin packages cache path
#
pkg_cache_dir=$(cygpath -w "$LFTP4WIN_ROOT/.pkg-cache")
#
sed -ri 's#(.*)\.pkg-cache$#'"\t${pkg_cache_dir//\\/\\\\}"'#' /etc/setup/setup.rc
#
{CORE}## Say where the home folder is, for ssh and others that ask for the home of the account and not for HOME
#
# At each start, because the folder can be moved. In nsswitch.conf %_ is a space and %% a percent sign. It cannot hold a name with a #
#
account_home="${HOME//%/%%}"
account_home="${account_home// /%_}"
[[ "$account_home" == *'#'* ]] && account_home='env'
account_file="# Written by LFTP4WIN at each start. Cygwin takes the user and group from
# Windows, and the home folder is the one of this install.
passwd: db
group: db
db_home: $account_home
db_shell: /bin/bash"
[[ "$(cat /etc/nsswitch.conf 2> /dev/null)" == "$account_file" ]] || printf '%s\n' "$account_file" > /etc/nsswitch.conf
#
## Installing apt-cyg package manager to home folder ~/bin
#
# This one version, checked by its hash, and only when it is not there yet
#
if [[ ! -s ~/bin/apt-cyg ]]; then
    apt_cyg_url="https://raw.githubusercontent.com/kou1okada/apt-cyg/28cc56ae7b559785d78c80340435b267292d0285/apt-cyg"
    apt_cyg_sha256="28e99c11f6e50390d3e0d3b774c46b80d586b61695b9ec08e0edd957de7ea0f6"
    rm -f ~/bin/apt-cyg
    if curl -q -fsSL --proto =https --tlsv1.2 -o ~/bin/apt-cyg.new "$apt_cyg_url" && [[ "$(sha256sum < ~/bin/apt-cyg.new)" == "$apt_cyg_sha256 "* ]]; then
        mv -f ~/bin/apt-cyg.new ~/bin/apt-cyg
    else
        rm -f ~/bin/apt-cyg.new
        echo "apt-cyg could not be downloaded, or is not the file it should be. The next start tries again."
    fi
fi
#
set HISTFILE
'@.Replace("{CORE}", $update)
}

function Get-TerminalText {
  param([bool]$Core)
  $conemu = @'
if "%TERMINAL%" == "conemu" (
  start "" "%LFTP4WIN_ROOT%\applications\conemu\ConEmu64.exe" -cmd {Bash::bash}
)

'@
  if (-not $Core) { $conemu = '' }
  @'
@echo off
setlocal enabledelayedexpansion

set LFTP4WIN_BASE=%~dp0
set LFTP4WIN_ROOT=%~dp0system

set PATH=%LFTP4WIN_ROOT%\bin
set HOME=%LFTP4WIN_BASE%home
rem What is set in Windows does not steer the programs in here.
for %%v in (XDG_CACHE_HOME XDG_CONFIG_DIRS XDG_CONFIG_HOME XDG_DATA_DIRS XDG_DATA_HOME XDG_RUNTIME_DIR XDG_STATE_HOME LFTP_HOME CURL_HOME BASH_ENV ENV CHERE_INVOKING) do set "%%v="
set CYGWIN=winsymlinks:sys
set SHELL=/bin/bash

set TERMINAL=mintty

IF EXIST "%LFTP4WIN_ROOT%\portable-init.sh" "%LFTP4WIN_ROOT%\bin\bash" -li "%LFTP4WIN_ROOT%\portable-init.sh"

set LIST=
for %%x in ("%LFTP4WIN_BASE%keys\*.ppk") do set LIST=!LIST! "%%x"
IF exist "%LFTP4WIN_BASE%keys\*.ppk" (
start "" "%LFTP4WIN_ROOT%\applications\kitty\kageant.exe" %LIST:~1%
)

{CONEMU}
if "%TERMINAL%" == "mintty" (
  start "" "%LFTP4WIN_ROOT%\bin\mintty.exe" --nopin --title LFTP4WIN -e /bin/bash -li
)

if "%TERMINAL%" == "wt" (
  start "" wt -w 0 nt --title LFTP4WIN "%LFTP4WIN_ROOT%\bin\bash.exe" -li
)
'@.Replace('{CONEMU}', $conemu)
}

# Nothing is lost when one of these cannot be deleted, so that does not fail the install.
function Remove-Leftover {
  param([string[]]$Path)
  foreach ($item in $Path) {
    try {
      # Not Remove-Item: in Windows PowerShell it can follow a link and empty the folder it leads to.
      if ([IO.Directory]::Exists($item)) { [IO.Directory]::Delete($item, $true) } else { [IO.File]::Delete($item) }
    } catch {
      Write-Warning "Could not delete ${item}: $($_.Exception.GetBaseException().Message)"
    }
  }
}

function Install-Lftp4win {
  $base = Split-Path $env:LFTP4WIN_SELF -Parent
  $root = Join-Path $base 'system'
  $temp = Join-Path $root 'tmp'

  # A space at the end of a settings line is easy to leave and hard to see. Quotes are not part of a value either.
  foreach ($name in 'PROXY_HOST', 'PROXY_PORT', 'CYGWIN_PACKET_MANAGER', 'CYGWIN_PACKAGES', 'INSTALL_LFTP4WIN_CORE', 'LFTP4WIN_CORE_URL', 'CYGWIN_MIRROR', 'DELETE_CYGWIN_PACKAGE_CACHE') {
    [Environment]::SetEnvironmentVariable($name, "$([Environment]::GetEnvironmentVariable($name))".Trim(" `t`""))
  }
  $core = $env:INSTALL_LFTP4WIN_CORE -eq 'yes'

  if (-not [Environment]::Is64BitOperatingSystem) { throw 'Cygwin needs a 64-bit Windows.' }

  # What Cygwin's setup and the programs of the install find in the environment.
  $env:LFTP4WIN_BASE = $base
  $env:LFTP4WIN_ROOT = $root
  $env:HOME = Join-Path $base 'home'
  $env:SHELL = '/bin/bash'
  # Links that survive a copy, and nothing that is set in Windows steers them.
  $env:CYGWIN = 'winsymlinks:sys'
  Remove-Item -Path Env:XDG_*, Env:LFTP_HOME, Env:CURL_HOME, Env:BASH_ENV, Env:ENV, Env:CHERE_INVOKING -ErrorAction SilentlyContinue

  Write-Title 'Installing [Cygwin Portable]'
  foreach ($folder in "$root\etc", $temp) { $null = [IO.Directory]::CreateDirectory($folder) }

  $setup = $archive = $null
  try {
    Write-Host "Downloading some files, it can take a minute or two`n"
    $setup = Get-CygwinSetup -Folder $temp
    if ($core) { $archive = Get-CoreArchive -Uri $env:LFTP4WIN_CORE_URL -Folder $temp }

    Write-Host "`nRunning Cygwin setup`n"
    Install-Cygwin -Setup $setup -Root $root
    Set-CygwinConfig -Root $root -HomeFolder $env:HOME
    if ($core) { Expand-Core -Archive $archive -Root $root -Destination $base }
  } finally {
    foreach ($file in $setup, $archive) { if ($file) { $file.Dispose() } }
    Remove-Leftover -Path "$temp\setup-x86_64.exe", "$temp\lftp4win_core.zip"
  }

  # A skeleton from an earlier install goes on needing its parts of these files, also when this one unpacked none.
  $hasCore = [IO.File]::Exists("$root\.core-installed")
  $updater = "$base\LFTP4WIN-updater.cmd"
  $terminal = "$base\LFTP4WIN-terminal.cmd"
  Write-Host "`nCreating updater [$updater]"
  Write-TextFile -Path $updater -Text (Get-UpdaterText) -NewLine "`r`n"
  Write-Host "Creating [$root\portable-init.sh]"
  Write-TextFile -Path "$root\portable-init.sh" -Text (Get-PortableInitText -Core $hasCore) -NewLine "`n"
  Write-Host "Creating launcher [$terminal]"
  Write-TextFile -Path $terminal -Text (Get-TerminalText -Core $hasCore) -NewLine "`r`n"

  Remove-Leftover -Path "$root\Cygwin.bat", "$root\Cygwin.ico", "$root\Cygwin-Terminal.ico"
  if ($env:DELETE_CYGWIN_PACKAGE_CACHE -eq 'yes') { Remove-Leftover -Path "$root\.pkg-cache" }

  Write-Host 'Resetting the permissions of the files, which takes some seconds'
  if (-not (Reset-Permission -Root $root)) {
    Write-Warning "Not every permission could be reset.$(if ($hasCore) { " If files cannot be opened, run: $base\help\troubleshooting - ownership.cmd" })"
  }
  # By its time, the next start sees that this is done. What is in it is the folder of the last start, and stays.
  [IO.File]::AppendAllText("$root\.install-place", '')
  [IO.File]::SetLastWriteTimeUtc("$root\.install-place", [DateTime]::UtcNow)

  Write-Title 'Installing [LFTP4WIN Portable] succeeded.'
  Write-Host "Use [$terminal] to launch LFTP4WIN Portable."
}

try {
  if ($env:LFTP4WIN_DEBUG) { Set-PSDebug -Trace 1 }
  Install-Lftp4win
  exit 0
} catch {
  $failure = $_.Exception.GetBaseException()
  Write-Host "`n$($failure.Message)"
  Write-Title 'Installing [LFTP4WIN Portable] FAILED!'
  # That of the program that failed, when it was one.
  if ($failure.Data['ExitCode']) { exit $failure.Data['ExitCode'] }
  exit 1
}
