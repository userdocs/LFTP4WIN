#Requires -Version 7
<#
.SYNOPSIS
  Checks what the installer does, in seconds and without installing Cygwin.

.DESCRIPTION
  Runs a copy of LFTP4WIN-installer.cmd with a stand-in for Cygwin's setup. The
  stand-in writes down how it was called and puts small stand-ins for the few
  Cygwin programs the installer uses into system\bin. bsdtar is the tar.exe of
  Windows, which is the same program. Test-Install.ps1 does the real thing.

  Nothing in the installer knows about this. The copy gets one function put in
  the place of another, the one that downloads Cygwin's setup and checks it.
  Test-Download.ps1 checks that one. The installer from before PowerShell can be
  run too, to compare: it runs the first curl.exe on PATH, and that is the
  stand-in. It fails the checks for what has changed since.

  The real curl.exe must never be found here. With it, the old installer makes a
  real install.

  tests/golden holds the files the installer must generate, byte for byte.

.PARAMETER InstallerPath
  The installer to test. Defaults to the one in this repository.
#>
[CmdletBinding()]
param([string]$InstallerPath = (Join-Path $PSScriptRoot '..\LFTP4WIN-installer.cmd'))

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Common.ps1') -TestTitle 'Feature test'

$latin1 = [Text.Encoding]::GetEncoding(28591)
$installerText = $latin1.GetString([IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $InstallerPath).Path))
$isPowerShell = $installerText.StartsWith('<# :')
$golden = Join-Path $PSScriptRoot 'golden'

# Without the one function that is replaced below, every case here would make a real install.
if ($isPowerShell) {
  if ([regex]::Matches($installerText, '(?m)^function Get-CygwinSetup \{').Count -ne 1) { throw 'The installer has no Get-CygwinSetup, so a real install would be made.' }
} elseif (-not $installerText.Contains('where /q curl')) {
  throw 'This is neither the installer nor the one from before PowerShell.'
}

$work = New-InstallFolder -Path (Join-Path ([IO.Path]::GetTempPath()) ('lftp4win-features-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)))
$tools = Join-Path $work 'tools'
$standIn = Join-Path $tools 'curl.exe'

# One program, which goes by the name it is started under.
$source = @'
using System;
using System.IO;
using System.Linq;

static class StandIn {
  static string After(string[] args, string name) {
    int at = Array.IndexOf(args, name);
    return at < 0 ? null : args[at + 1];
  }

  static int Main(string[] args) {
    string self = System.Reflection.Assembly.GetExecutingAssembly().Location;
    string name = Path.GetFileNameWithoutExtension(self).ToLowerInvariant();
    string log = Environment.GetEnvironmentVariable("STANDIN_LOG");
    File.AppendAllText(log, name + "\t" + string.Join("\t", args) + "\n");

    if (name.StartsWith("setup")) {
      string code = Environment.GetEnvironmentVariable("STANDIN_EXIT");
      if (!string.IsNullOrEmpty(code)) return int.Parse(code);
      // Whether the files that were checked can still be changed now. A running program can be renamed, not written to.
      string held = "yes";
      try { File.Move(self, self + ".moved"); File.Move(self + ".moved", self); held = "no"; } catch (IOException) { }
      string zip = Path.Combine(Path.GetDirectoryName(self), "lftp4win_core.zip");
      if (!File.Exists(zip)) held = "no zip";
      else try { using (File.Open(zip, FileMode.Open, FileAccess.Write, FileShare.ReadWrite)) held = "no"; } catch (IOException) { }
      File.AppendAllText(log, "held\t" + held + "\n");
      File.AppendAllText(log, "home\t" + Environment.GetEnvironmentVariable("HOME") + "\n");
      File.AppendAllText(log, "cygwin\t" + Environment.GetEnvironmentVariable("CYGWIN") + "\n");
      string[] outside = { "LFTP_HOME", "CURL_HOME", "BASH_ENV", "ENV", "CHERE_INVOKING", "GROUP", "GRP" };
      foreach (string set in Environment.GetEnvironmentVariables().Keys)
        if (set.StartsWith("XDG_") || outside.Contains(set)) File.AppendAllText(log, "outside\t" + set + "\n");
      string root = After(args, "--root");
      string bin = Path.Combine(root, "bin");
      Directory.CreateDirectory(bin);
      Directory.CreateDirectory(Path.Combine(root, "etc"));
      foreach (string tool in new[] { "bash", "curl", "mkgroup", "ln", "touch", "sed", "cut" })
        File.Copy(self, Path.Combine(bin, tool + ".exe"), true);
      File.Copy(Path.Combine(Environment.SystemDirectory, "tar.exe"), Path.Combine(bin, "bsdtar.exe"), true);
      // Cygwin comes with one of its own.
      File.WriteAllText(Path.Combine(root, "etc", "nsswitch.conf"), "# Cygwin's own\n");
      foreach (string left in new[] { "Cygwin.bat", "Cygwin.ico", "Cygwin-Terminal.ico" })
        File.WriteAllText(Path.Combine(root, left), "x");
      string cache = After(args, "--local-package-dir");
      Directory.CreateDirectory(cache);
      File.WriteAllText(Path.Combine(cache, "package.tar"), "x");
      return 0;
    }

    switch (name) {
      case "curl":
        if (Environment.GetEnvironmentVariable("STANDIN_OFFLINE") == "yes") return 7;
        string url = args.First(a => a.Contains("://"));
        string target = After(args, "-o");
        if (url.Contains("setup-x86_64")) File.Copy(self, target, true);
        else if (url.EndsWith("requirements")) File.WriteAllText(target, "curl,lftp\n");
        else if (url.StartsWith("file:")) File.Copy(new Uri(url).LocalPath, target, true);
        else return 22;
        return 0;
      case "ln":
        // The first Cygwin program after the setup. Cygwin reads the file when a program starts.
        string accounts = Path.Combine(Path.GetDirectoryName(self), "..", "etc", "nsswitch.conf");
        File.AppendAllText(log, "accounts\t" + (File.ReadAllText(accounts).Contains("db_home: /cygdrive/") ? "yes" : "no") + "\n");
        return 0;
      case "touch":
        File.WriteAllText(args.Last(), "");
        return 0;
      case "sed":
        File.WriteAllText(args.Last(), File.ReadAllText(args.Last()).Replace("\r\n", "\n"));
        return 0;
      default:
        return 0;
    }
  }
}
'@

# A program that shows it was run, to lie beside the installer.
$plantedSource = @'
using System.IO;
static class Planted {
  static int Main() {
    string self = System.Reflection.Assembly.GetExecutingAssembly().Location;
    File.AppendAllText(Path.Combine(Path.GetDirectoryName(self), "planted-ran.txt"), Path.GetFileName(self) + "\n");
    return 0;
  }
}
'@

# Puts programs or batch files into a folder that leave planted-ran.txt when they
# are run. A virus scanner can refuse a program that was only just written, and a
# check would then pass for nothing, so each must run once first.
function Add-Planted {
  param([string]$Dir, [string[]]$Program = @(), [string[]]$Batch = @())
  $files = @(
    foreach ($name in $Program) { Copy-Item -LiteralPath $planted -Destination "$Dir\$name.exe"; "$Dir\$name.exe" }
    foreach ($name in $Batch) { [IO.File]::WriteAllText("$Dir\$name.cmd", "@>`"%~dp0planted-ran.txt`" type nul`r`n"); "$Dir\$name.cmd" }
  )
  foreach ($file in $files) {
    for ($try = 1; -not (Test-Path -LiteralPath "$Dir\planted-ran.txt"); $try++) {
      if ($try -gt 60) { throw "This PC does not run $file, so nothing can be shown with it." }
      if ($try -gt 1) { Start-Sleep -Milliseconds 500 }
      # Not with &, which puts quotes of its own around this.
      $start = [Diagnostics.ProcessStartInfo]::new($env:ComSpec, "/d /s /c `"`"$file`" < nul > nul 2>&1`"")
      $start.UseShellExecute = $false
      [Diagnostics.Process]::Start($start).WaitForExit()
    }
    Remove-Item -LiteralPath "$Dir\planted-ran.txt"
  }
}

# Makes a zip of the names and texts given. A name that starts with "link:" is a
# symbolic link to its text.
function New-Zip {
  param([string]$Path, [Collections.IDictionary]$Entry)
  $stream = [IO.File]::Create($Path)
  $zip = [IO.Compression.ZipArchive]::new($stream, 'Create')
  foreach ($name in $Entry.Keys) {
    $item = $zip.CreateEntry(($name -replace '^link:'))
    if ($name -like 'link:*') { $item.ExternalAttributes = 0xA1FF -shl 16 }
    $writer = [IO.StreamWriter]::new($item.Open())
    $writer.Write($Entry[$name])
    $writer.Dispose()
  }
  $zip.Dispose()
  if (@($Entry.Keys) -like 'link:*') {
    # Say that the zip was made on Unix, where the attributes can mean a link.
    $bytes = [IO.File]::ReadAllBytes($Path)
    for ($i = 0; $i -lt $bytes.Length - 5; $i++) {
      if ($bytes[$i] -eq 0x50 -and $bytes[$i + 1] -eq 0x4B -and $bytes[$i + 2] -eq 1 -and $bytes[$i + 3] -eq 2) { $bytes[$i + 5] = 3 }
    }
    [IO.File]::WriteAllBytes($Path, $bytes)
  }
}

# A small skeleton, with more files or others when given.
function New-Skeleton {
  param([string]$Name, [Collections.IDictionary]$More = @{})
  $top = 'LFTP4WIN-CORE-master'
  $entry = [ordered]@{
    "$top/system/.core-cleanup"  = '# nothing'
    "$top/system/etc/lftp.conf"  = 'from the skeleton'
    "$top/home/.bashrc"          = 'from the skeleton'
    "$top/.gitattributes"        = 'x'
    "$top/README.md"             = 'x'
    "$top/LICENSE.txt"           = 'x'
    "$top/docs/a.md"             = 'x'
  }
  foreach ($key in $More.Keys) { $entry[$key] = $More[$key] }
  $path = Join-Path $work "$Name.zip"
  New-Zip -Path $path -Entry $entry
  ([Uri]$path).AbsoluteUri
}

# Puts the installer into a folder, with settings changed as a user would.
function New-Case {
  param([string]$Folder, [hashtable]$Setting = @{}, [switch]$NoWindowsPowerShell, [switch]$NoPowerShell7)
  $dir = Join-Path $work $Folder
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
  $text = $installerText
  foreach ($name in $Setting.Keys) {
    $line = [regex]"(?m)^set $name=[^\r\n]*"
    if ($line.Matches($text).Count -ne 1) { throw "The installer has not one line that sets $name." }
    $text = $line.Replace($text, "set $name=$($Setting[$name])".Replace('$', '$$'))
  }
  if ($isPowerShell) {
    $last = $text.LastIndexOf("`r`ntry {`r`n")
    if ($last -lt 0) { throw 'The start of the installer was not found.' }
    $text = $text.Insert($last, "`r`nfunction Get-CygwinSetup { param([string]`$Folder) `$file = Join-Path `$Folder 'setup-x86_64.exe'; [IO.File]::Copy(`$env:STANDIN, `$file, `$true); [IO.File]::Open(`$file, 'Open', 'Read', 'Read') }")
  }
  if ($NoWindowsPowerShell) {
    # The first is the installer's own. The other one is in the updater it writes.
    $at = $text.IndexOf('v1.0\powershell.exe')
    if ($at -lt 0) { throw 'The path of Windows PowerShell was not found.' }
    $text = $text.Remove($at, 'v1.0\powershell.exe'.Length).Insert($at, 'v1.0\gone.exe')
  }
  if ($NoPowerShell7) {
    # Not with another ProgramFiles in the environment: Windows puts its own back for each program it starts.
    $at = $text.IndexOf('PowerShell\7\pwsh.exe')
    if ($at -lt 0) { throw 'The path of PowerShell 7 was not found.' }
    $text = $text.Remove($at, 'PowerShell\7\pwsh.exe'.Length).Insert($at, 'PowerShell\7\gone.exe')
  }
  [IO.File]::WriteAllBytes("$dir\LFTP4WIN-installer.cmd", $latin1.GetBytes($text))
  $dir
}

# Starts the installer in the folder.
function Start-Case {
  param([string]$Dir, [string]$CoreUrl, [string]$Argument, [hashtable]$Environment = @{}, [string]$From = $Dir, [string]$File = 'LFTP4WIN-installer.cmd', [string]$InputFile = 'nul')
  $log = "$Dir.log"
  Remove-Item -LiteralPath $log -ErrorAction SilentlyContinue
  $set = @{
    LFTP4WIN_UNATTENDED = '1'; LFTP4WIN_CORE_URL = $CoreUrl; STANDIN = $standIn; STANDIN_LOG = $log; STANDIN_EXIT = $null; STANDIN_OFFLINE = $null
    NoDefaultCurrentDirectoryInExePath = $null; LFTP4WIN_DEBUG = $null; HOME = "$work\another home"
    PATH = "$tools;$env:SystemRoot\System32;$env:SystemRoot"
  }
  foreach ($name in $Environment.Keys) { $set[$name] = $Environment[$name] }
  $start = [Diagnostics.ProcessStartInfo]::new($env:ComSpec)
  $start.Arguments = "/d /s /c `"`"$Dir\$File`" $Argument < `"$InputFile`" 2>&1`""
  $start.WorkingDirectory = $From
  $start.UseShellExecute = $false
  $start.CreateNoWindow = $true
  $start.RedirectStandardOutput = $true
  foreach ($name in $set.Keys) {
    if ($null -eq $set[$name]) { $null = $start.Environment.Remove($name) } else { $start.Environment[$name] = $set[$name] }
  }
  $process = [Diagnostics.Process]::Start($start)
  $reading = $process.StandardOutput.ReadToEndAsync()
  [pscustomobject]@{ Process = $process; Reading = $reading; Dir = $Dir; Log = $log }
}

# Waits for it and gives what came of it.
function Complete-Case {
  param($Case)
  $process = $Case.Process
  $ended = $process.WaitForExit(120000)
  if (-not $ended) { $process.Kill($true) }
  $calls = @(if (Test-Path -LiteralPath $Case.Log) { Get-Content -LiteralPath $Case.Log })
  $setup = @($calls | Where-Object { $_ -like 'setup*' })
  [pscustomobject]@{
    Dir = $Case.Dir; Exit = if ($ended) { $process.ExitCode }; Text = $Case.Reading.Result
    Calls = $calls; Setup = @(if ($setup) { $setup[0].Split("`t") | Select-Object -Skip 1 })
  }
}

function Invoke-Case { Complete-Case (Start-Case @args) }

# The word after a name in what Cygwin's setup was given.
function Get-SetupValue {
  param($Run, [string]$Name)
  $at = [Array]::IndexOf([string[]]$Run.Setup, $Name)
  if ($at -ge 0) { $Run.Setup[$at + 1] }
}

function Test-Golden {
  param([string]$When, [string]$Dir, [string]$Folder = $golden)
  Test-That "${When}: generates system\etc\nsswitch.conf as it should be" {
    $latin1.GetString([IO.File]::ReadAllBytes("$Dir\system\etc\nsswitch.conf")) -ceq $latin1.GetString([Text.Encoding]::UTF8.GetBytes((Get-ExpectedAccountFile -InstallDir $Dir)))
  }
  foreach ($file in 'LFTP4WIN-updater.cmd', 'LFTP4WIN-terminal.cmd', 'system\portable-init.sh', 'system\etc\fstab') {
    $from = Join-Path $Folder (Split-Path $file -Leaf)
    if (-not (Test-Path -LiteralPath $from)) { $from = Join-Path $golden (Split-Path $file -Leaf) }
    Test-That "${When}: generates $file as it should be" {
      $latin1.GetString([IO.File]::ReadAllBytes("$Dir\$file")) -ceq $latin1.GetString([IO.File]::ReadAllBytes($from))
    }
  }
}

try {
  New-Item -ItemType Directory -Path $tools | Out-Null
  New-Program -Source $source -Path $standIn
  $skeleton = New-Skeleton -Name 'skeleton'

  # -------------------------------------------------------------------------
  Write-Host '== As it comes'
  $dir = New-Case -Folder 'default'
  $outside = @{ CYGWIN = 'winsymlinks:native' }
  foreach ($name in 'XDG_CONFIG_HOME', 'XDG_RUNTIME_DIR', 'LFTP_HOME', 'CURL_HOME', 'BASH_ENV', 'ENV', 'CHERE_INVOKING') { $outside[$name] = "$work\outside" }
  $run = Invoke-Case -Dir $dir -CoreUrl $skeleton -Environment $outside
  if ($run.Exit -ne 0) { Write-Host $run.Text }
  Test-That 'default: ends with exit code 0' { $run.Exit -eq 0 -and $run.Text -match 'Installing \[LFTP4WIN Portable\] succeeded' }
  Test-That 'default: Cygwin setup gets the switches it always got' {
    $given = $run.Setup | Where-Object { $_ -like '--*' } | Sort-Object
    $want = '--no-admin', '--site', '--root', '--local-package-dir', '--no-shortcuts', '--no-desktop', '--delete-orphans', '--upgrade-also', '--no-replaceonreboot', '--no-write-registry', '--quiet-mode', '--packages' | Sort-Object
    ($given -join ' ') -ceq ($want -join ' ')
  }
  Test-That 'default: installs into its own folder' {
    (Get-SetupValue $run '--root') -eq "$dir\system" -and (Get-SetupValue $run '--local-package-dir') -eq "$dir\system\.pkg-cache"
  }
  Test-That 'default: the mirror' { (Get-SetupValue $run '--site') -ceq 'https://www.mirrorservice.org/sites/sourceware.org/pub/cygwin/' }
  Test-That 'default: the packages' {
    (Get-SetupValue $run '--packages') -ceq 'wget,ca-certificates,gnupg,bsdtar,bash-completion,curl,lftp,ssh-pageant,openssh,openssl,sshpass,procps-ng'
  }
  Test-That 'default: Cygwin setup gets none of the variables set outside' { $run.Setup -and -not ($run.Calls -like "outside`t*") }
  Test-That 'default: Cygwin makes links that survive a copy' { $run.Calls -ccontains "cygwin`twinsymlinks:sys" }
  Test-That 'default: writes no passwd and no group' { -not (Test-Path -LiteralPath "$dir\system\etc\passwd") -and -not (Test-Path -LiteralPath "$dir\system\etc\group") }
  Test-That 'default: says where the user comes from before a Cygwin program runs' { $run.Calls -ccontains "accounts`tyes" }
  Test-That 'default: Cygwin setup gets the home here, not another one' { $run.Calls -ccontains "home`t$dir\home" }
  Test-That 'default: links the terminfo folder' { ($run.Calls -replace "'") -ccontains "ln`t-fsn`t../usr/share/terminfo`t/lib/terminfo" }
  Test-That 'default: unpacks the skeleton' { (Get-Content -LiteralPath "$dir\system\etc\lftp.conf") -eq 'from the skeleton' -and (Test-Path -LiteralPath "$dir\home\.bashrc") }
  Test-That 'default: marks the skeleton as installed' { Test-Path -LiteralPath "$dir\system\.core-installed" }
  Test-Golden -When 'default' -Dir $dir
  $left = '.gitattributes', 'README.md', 'LICENSE.txt', 'docs', 'system\.pkg-cache', 'system\Cygwin.bat', 'system\Cygwin.ico', 'system\Cygwin-Terminal.ico', 'system\tmp\lftp4win_core.zip', 'system\tmp\setup-x86_64.exe'
  foreach ($file in $left) { Test-That "default: leaves no $file" { -not (Test-Path -LiteralPath "$dir\$file") } }
  Test-That 'default: unattended, it does not wait' { $run.Text -notmatch 'Input redirection is not supported' }

  # -------------------------------------------------------------------------
  Write-Host ''
  Write-Host '== A second install over the first'
  Set-Content -LiteralPath "$dir\system\etc\lftp.conf" -Value 'changed by the user'
  Set-Content -LiteralPath "$dir\home\my own file.txt" -Value 'mine'
  # An install from before nsswitch.conf has this one, which Cygwin no longer reads.
  Set-Content -LiteralPath "$dir\system\etc\passwd" -Value 'from before'
  # An older skeleton has a mount table of its own.
  $older = New-Skeleton -Name 'older' -More @{ 'LFTP4WIN-CORE-master/system/etc/fstab' = 'from an older skeleton' }
  $run = Invoke-Case -Dir $dir -CoreUrl $older
  Test-That 'again: ends with exit code 0' { $run.Exit -eq 0 }
  Test-Golden -When 'again, with an older skeleton' -Dir $dir
  Test-That 'again: leaves an old passwd alone' { (Get-Content -LiteralPath "$dir\system\etc\passwd") -eq 'from before' }
  Test-That 'again: puts the skeleton back as it came' { (Get-Content -LiteralPath "$dir\system\etc\lftp.conf") -eq 'from the skeleton' }
  Test-That 'again: leaves what is not in the skeleton' { (Get-Content -LiteralPath "$dir\home\my own file.txt") -eq 'mine' }

  # To get a new updater and keep the skeleton as it is. What is there has to go on working.
  Set-Content -LiteralPath "$dir\system\etc\lftp.conf" -Value 'changed by the user'
  $null = New-Case -Folder 'default' -Setting @{ INSTALL_LFTP4WIN_CORE = 'no' }
  $run = Invoke-Case -Dir $dir -CoreUrl $skeleton
  Test-That 'again, without the skeleton: leaves the one that is there' { $run.Exit -eq 0 -and (Get-Content -LiteralPath "$dir\system\etc\lftp.conf") -eq 'changed by the user' }
  Test-Golden -When 'again, without the skeleton' -Dir $dir

  # -------------------------------------------------------------------------
  Write-Host ''
  Write-Host '== Settings changed at the top of the file'
  $dir = New-Case -Folder 'settings' -Setting @{
    CYGWIN_PACKET_MANAGER = 'yes'; CYGWIN_PACKAGES = 'curl,lftp,nano'; INSTALL_LFTP4WIN_CORE = 'no'
    CYGWIN_MIRROR = 'https://mirror.invalid/cygwin/'; DELETE_CYGWIN_PACKAGE_CACHE = 'no'
  }
  $run = Invoke-Case -Dir $dir -CoreUrl $skeleton
  Test-That 'settings: ends with exit code 0' { $run.Exit -eq 0 }
  Test-That 'settings: the packages' { (Get-SetupValue $run '--packages') -ceq 'curl,lftp,nano' }
  Test-That 'settings: the mirror' { (Get-SetupValue $run '--site') -ceq 'https://mirror.invalid/cygwin/' }
  Test-That 'settings: opens the package manager' { $run.Setup -ccontains '--package-manager' }
  Test-That 'settings: keeps the package cache' { Test-Path -LiteralPath "$dir\system\.pkg-cache\package.tar" }
  Test-That 'settings: installs no skeleton' { -not (Test-Path -LiteralPath "$dir\home") -and -not (Test-Path -LiteralPath "$dir\system\.core-installed") }
  Test-Golden -When 'settings' -Dir $dir -Folder "$golden\nocore"
  # Nothing but the installer and the updater resets permissions there, because the start that does it is the skeleton's.
  $file = "$dir\system\etc\own"
  Set-Content -LiteralPath $file -Value 'x'
  Set-OwnPermission $file
  # A folder that cannot be looked into before its own permissions are reset, with a link below it. Here and not with a
  # real start, because Cygwin lets what it starts as administrator look into every folder.
  $locked = "$dir\system\usr\own-locked"
  $beyond = Join-Path $work 'beyond'
  $null = [IO.Directory]::CreateDirectory("$locked\sub"), [IO.Directory]::CreateDirectory($beyond)
  foreach ($path in "$locked\sub\file", "$beyond\file") { Set-Content -LiteralPath $path -Value 'x'; Set-OwnPermission $path }
  New-Item -ItemType Junction -Path "$locked\sub\beyond" -Target $beyond | Out-Null
  Test-That 'settings: three files have permissions of their own, for this test' { (Test-OwnPermission $file) -and (Test-OwnPermission "$locked\sub\file") -and (Test-OwnPermission "$beyond\file") }
  & "$env:SystemRoot\System32\icacls.exe" $locked /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' /q | Out-Null
  Test-That 'settings: and one folder cannot be read' { try { $null = [IO.Directory]::GetFiles($locked); $false } catch { $true } }
  $run = Invoke-Case -Dir $dir -CoreUrl $skeleton
  Test-That 'settings: the installer resets them' { $run.Exit -eq 0 -and -not (Test-OwnPermission $file) }
  Test-That 'settings: and those in the folder that could not be read' { -not (Test-OwnPermission "$locked\sub\file") }
  Test-That 'settings: but not behind a link there' { Test-OwnPermission "$beyond\file" }
  [IO.Directory]::Delete("$locked\sub\beyond")
  Set-OwnPermission $file
  # Nobody can sign the stand-in for Cygwin's setup, so this copy takes it as it is.
  $unsigned = Join-Path $work 'unsigned.txt'
  [IO.File]::WriteAllText($unsigned, "y`r`nn`r`ny`r`n")
  Copy-Replaced -Source "$dir\LFTP4WIN-updater.cmd" -Destination "$dir\unsigned.cmd" -Old '$good = Test-CygwinSignature' -New '$good = $true #'
  $run = Invoke-Case -Dir $dir -File 'unsigned.cmd' -InputFile $unsigned
  # There is no skeleton to update here, so the updater may not ask, and not replace the installer with its settings.
  $none = Join-Path $work 'none.txt'
  [IO.File]::WriteAllText($none, "n`r`nn`r`n")
  $was = (Get-FileHash -LiteralPath "$dir\LFTP4WIN-installer.cmd").Hash
  $noCore = Invoke-Case -Dir $dir -File 'LFTP4WIN-updater.cmd' -InputFile $none
  Test-That 'settings: the updater offers no update of a skeleton that is not there' {
    $noCore.Exit -eq 0 -and $noCore.Text -notmatch 'core files' -and -not $noCore.Calls -and (Get-FileHash -LiteralPath "$dir\LFTP4WIN-installer.cmd").Hash -eq $was
  }
  Test-That 'settings: and the updater, after a run of Cygwin setup' { $run.Setup -and $run.Exit -eq 0 -and -not (Test-OwnPermission $file) }

  $dir = New-Case -Folder 'proxy' -Setting @{ PROXY_HOST = 'proxy.invalid'; PROXY_PORT = '3128' }
  $run = Invoke-Case -Dir $dir -CoreUrl $skeleton
  Test-That 'proxy: Cygwin setup is told of it' { $run.Exit -eq 0 -and (Get-SetupValue $run '--proxy') -ceq 'proxy.invalid:3128' }

  # -------------------------------------------------------------------------
  Write-Host ''
  Write-Host '== When it fails, and how it is started'
  $dir = New-Case -Folder 'failing'
  $run = Invoke-Case -Dir $dir -CoreUrl $skeleton -Environment @{ STANDIN_EXIT = '3' }
  Test-That 'failing: gives the exit code of the setup that failed' { $run.Exit -eq 3 }
  # A large one, as Windows gives when a program cannot start, and through PowerShell 7.
  $large = Invoke-Case -Dir (New-Case -Folder 'failing-7' -NoWindowsPowerShell) -CoreUrl $skeleton -Environment @{ STANDIN_EXIT = '-1073741515' }
  Test-That 'failing: gives a negative exit code too, with PowerShell 7' { $large.Exit -eq -1073741515 }
  Test-That 'failing: says so' { $run.Text -match 'Installing \[LFTP4WIN Portable\] FAILED' }
  Test-That 'failing: goes no further' { -not (Test-Path -LiteralPath "$dir\LFTP4WIN-updater.cmd") }

  $dir = New-Case -Folder 'debug'
  $plain = Invoke-Case -Dir $dir -CoreUrl $skeleton
  $debug = Invoke-Case -Dir $dir -CoreUrl $skeleton -Argument '--debug'
  Test-That '--debug: shows each command' { $debug.Exit -eq 0 -and $debug.Text.Length -gt 3 * $plain.Text.Length }
  $attended = Invoke-Case -Dir $dir -CoreUrl $skeleton -Environment @{ LFTP4WIN_UNATTENDED = $null }
  # The pause cannot wait without a console, and says that.
  Test-That 'attended: pauses at the end' { $attended.Exit -eq 0 -and $attended.Text -match 'Input redirection is not supported' }

  $dir = New-Case -Folder 'elsewhere'
  $other = New-InstallFolder -Path (Join-Path $work 'other')
  $run = Invoke-Case -Dir $dir -CoreUrl $skeleton -From $other
  Test-That 'started from another folder: installs beside the installer' {
    $run.Exit -eq 0 -and (Test-Path -LiteralPath "$dir\system\etc\lftp.conf") -and -not (Get-ChildItem -LiteralPath $other -Force)
  }

  # -------------------------------------------------------------------------
  # What the installer from before PowerShell never did.
  if ($isPowerShell) {
    Write-Host ''
    Write-Host '== Odd names'
    $odd = "a [b] & c! `$(d) 100% it's " + [char]0xE9
    foreach ($shell in 'Windows PowerShell', 'PowerShell 7') {
      $dir = New-Case -Folder "$odd $($shell.Length)" -NoWindowsPowerShell:($shell -eq 'PowerShell 7')
      $run = Invoke-Case -Dir $dir -CoreUrl $skeleton
      Test-That "$shell, odd folder name: installs there" {
        $run.Exit -eq 0 -and (Get-SetupValue $run '--root') -ceq "$dir\system" -and
        (Get-Content -LiteralPath "$dir\system\etc\lftp.conf") -eq 'from the skeleton'
      }
      Test-That "$shell, odd folder name: Cygwin setup gets the home here" { $run.Calls -ccontains "home`t$dir\home" }
      Test-Golden -When "$shell, odd folder name" -Dir $dir
    }
    # Cygwin takes the rest of a line from a # on for a comment, so this folder cannot be written there.
    $dir = New-Case -Folder 'number #1'
    $run = Invoke-Case -Dir $dir -CoreUrl $skeleton
    Test-That 'a folder with a # in its name: the home folder is left to HOME' {
      $run.Exit -eq 0 -and (Get-Content -LiteralPath "$dir\system\etc\nsswitch.conf") -ccontains 'db_home: env'
    }
    $dir = New-Case -Folder 'quotes' -Setting @{
      CYGWIN_PACKAGES = '"curl,lftp,nano"'; CYGWIN_MIRROR = '"https://mirror.invalid/cygwin/"'; CYGWIN_PACKET_MANAGER = '--package-manager'
    }
    $run = Invoke-Case -Dir $dir -CoreUrl $skeleton
    Test-That 'quotes around a setting are not part of it' {
      $run.Exit -eq 0 -and (Get-SetupValue $run '--packages') -ceq 'curl,lftp,nano' -and (Get-SetupValue $run '--site') -ceq 'https://mirror.invalid/cygwin/'
    }
    Test-That 'the switch itself opens the package manager too' { $run.Setup -ccontains '--package-manager' }
    $dir = New-Case -Folder 'spaces' -Setting @{ CYGWIN_PACKAGES = 'curl,lftp  '; INSTALL_LFTP4WIN_CORE = 'yes ' }
    $run = Invoke-Case -Dir $dir -CoreUrl $skeleton
    Test-That 'a space at the end of a settings line does no harm' {
      $run.Exit -eq 0 -and (Test-Path -LiteralPath "$dir\home\.bashrc") -and (Get-SetupValue $run '--packages') -ceq 'curl,lftp'
    }

    # -----------------------------------------------------------------------
    Write-Host ''
    Write-Host '== Programs lying beside the installer'
    $planted = Join-Path $work 'planted.exe'
    New-Program -Source $plantedSource -Path $planted
    $names = 'powershell', 'pwsh', 'cmd', 'curl', 'tar', 'bsdtar', 'timeout', 'mkgroup', 'mkpasswd', 'cygpath', 'ln', 'setup-x86_64'
    # Apart, because cmd takes the program when both kinds are there. call looks
    # for a batch file with the name of a command before it takes the command.
    foreach ($kind in 'program', 'batch file') {
      $dir = New-Case -Folder "planted $kind"
      if ($kind -eq 'program') { Add-Planted -Dir $dir -Program $names } else { Add-Planted -Dir $dir -Batch ($names + 'set', 'exit', 'if', 'echo') }
      $run = Invoke-Case -Dir $dir -CoreUrl $skeleton -Environment @{ LFTP4WIN_UNATTENDED = $null }
      Test-That "planted ${kind}: installs" { $run.Exit -eq 0 }
      Test-That "planted ${kind}: runs none of them" { -not (Test-Path -LiteralPath "$dir\planted-ran.txt") }
    }
    Test-That 'setup and the skeleton are held from their check on' { $run.Calls -ccontains "held`tyes" }
    # What cmd gets when a file with this name is dropped on the installer.
    $null = Invoke-Case -Dir $dir -CoreUrl $skeleton -Argument 'x)do,curl,.txt'
    Test-That 'a dropped file with a name like a command is not run' { -not (Test-Path -LiteralPath "$dir\planted-ran.txt") }
    # The one from the Store is found through LOCALAPPDATA.
    $noShell = @{ LOCALAPPDATA = "$work\none" }
    $dir = New-Case -Folder 'no-shell' -NoWindowsPowerShell -NoPowerShell7
    $run = Invoke-Case -Dir $dir -CoreUrl $skeleton -Environment $noShell
    if ($run.Text -notmatch 'PowerShell was not found') { Write-Host $run.Text }
    Test-That 'without any PowerShell: says so and fails' { $run.Exit -eq 1 -and $run.Text -match 'PowerShell was not found' -and -not $run.Setup }

    # -----------------------------------------------------------------------
    Write-Host ''
    Write-Host '== The updater it writes'
    $answers = Join-Path $work 'answers.txt'
    [IO.File]::WriteAllText($answers, "y`r`nn`r`ny`r`n")
    $dir = New-Case -Folder 'a folder'
    $null = Invoke-Case -Dir $dir -CoreUrl $skeleton
    # The curl of this install gives the stand-in for Cygwin's setup, which Cygwin did not sign.
    $run = Invoke-Case -Dir $dir -File 'LFTP4WIN-updater.cmd' -InputFile $answers
    $fetched = @($run.Calls | Where-Object { $_ -like 'curl*' })
    Test-That 'updater: does not run a setup program that Cygwin did not sign' { $run.Exit -eq 1 -and $fetched -and -not $run.Setup }
    Test-That 'updater: says why, and deletes it' { $run.Text -match 'not signed' -and -not (Get-ChildItem -LiteralPath "$dir\system\tmp" -Filter 'setup*') }
    # cmd gives the value of a variable with this name in place of the exit code.
    $steered = Invoke-Case -Dir $dir -File 'LFTP4WIN-updater.cmd' -InputFile $answers -Environment @{ ERRORLEVEL = '0' }
    Test-That 'updater: nor when a variable outside says that all is well' { $steered.Exit -eq 1 -and $steered.Text -match 'not signed' -and -not $steered.Setup }
    Test-That 'updater: does not say so when it could not look' {
      $file = "$dir\LFTP4WIN-updater.cmd"
      Copy-Replaced -Source $file -Destination "$dir\no-shell.cmd" -Old 'v1.0\powershell.exe' -New 'v1.0\gone.exe'
      Copy-Replaced -Source "$dir\no-shell.cmd" -Destination "$dir\no-shell.cmd" -Old 'PowerShell\7\pwsh.exe' -New 'PowerShell\7\gone.exe'
      $blind = Invoke-Case -Dir $dir -File 'no-shell.cmd' -InputFile $answers -Environment $noShell
      if ($blind.Text -notmatch 'PowerShell was not found') { Write-Host $blind.Text }
      $blind.Exit -eq 1 -and $blind.Text -match 'PowerShell was not found' -and $blind.Text -notmatch 'not signed' -and -not $blind.Setup
    }
    Test-That 'updater: nor when the check itself failed' {
      Copy-Replaced -Source "$dir\LFTP4WIN-updater.cmd" -Destination "$dir\no-check.cmd" -Old '$setup = [IO.File]::OpenRead(' -New 'throw ''cannot look''; $setup = [IO.File]::OpenRead('
      $blind = Invoke-Case -Dir $dir -File 'no-check.cmd' -InputFile $answers
      if ($blind.Text -notmatch 'could not be checked') { Write-Host $blind.Text }
      $blind.Exit -eq 1 -and $blind.Text -match 'could not be checked' -and $blind.Text -notmatch 'not signed' -and -not $blind.Setup -and -not (Get-ChildItem -LiteralPath "$dir\system\tmp" -Filter 'setup*')
    }
    Add-Planted -Dir $dir -Batch 'timeout', 'curl'
    $offline = Invoke-Case -Dir $dir -File 'LFTP4WIN-updater.cmd' -InputFile $answers -Environment @{ STANDIN_OFFLINE = 'yes' }
    Test-That 'updater: runs no program that lies beside it when a download fails' {
      $offline.Exit -eq 1 -and $offline.Text -match 'attempt 3/3' -and -not (Test-Path -LiteralPath "$dir\planted-ran.txt")
    }
    Test-That 'updater: curl skips the user''s settings, and takes HTTPS and no error page' {
      $fetched -and -not ($fetched -notlike "curl`t-q`t*") -and -not ($fetched -notlike "*`t--proto`t=https`t*") -and -not ($fetched -cnotmatch "`t-f\w*`t")
    }

    # -----------------------------------------------------------------------
    Write-Host ''
    Write-Host '== What is the user''s'
    # By the installer. The skeleton's system/.core-cleanup still deletes these at the first start.
    $dir = New-Case -Folder 'mine'
    New-Item -ItemType Directory -Path "$dir\docs", "$dir\system", "$work\kept" -Force | Out-Null
    foreach ($file in "$dir\README.md", "$dir\LICENSE.txt", "$dir\docs\mine.txt", "$work\kept\mine.txt") { Set-Content -LiteralPath $file -Value 'mine' }
    New-Item -ItemType Junction -Path "$dir\system\.pkg-cache" -Target "$work\kept" | Out-Null
    $run = Invoke-Case -Dir $dir -CoreUrl $skeleton
    foreach ($file in 'README.md', 'LICENSE.txt', 'docs\mine.txt') {
      Test-That "mine: $file is still there" { $run.Exit -eq 0 -and (Get-Content -LiteralPath "$dir\$file") -eq 'mine' }
    }
    Test-That 'mine: a folder that the package cache is a link to is not emptied' {
      (Get-Content -LiteralPath "$work\kept\mine.txt") -eq 'mine' -and -not (Test-Path -LiteralPath "$dir\system\.pkg-cache")
    }

    # -----------------------------------------------------------------------
    Write-Host ''
    Write-Host '== A skeleton that is not one'
    $top = 'LFTP4WIN-CORE-master'
    $bad = [ordered]@{}
    $bad['a page that says 404'] = Join-Path $work 'page.zip'
    [IO.File]::WriteAllText($bad['a page that says 404'], '404: Not Found')
    $bad['half a zip'] = Join-Path $work 'half.zip'
    $whole = [IO.File]::ReadAllBytes(([Uri]$skeleton).LocalPath)
    [IO.File]::WriteAllBytes($bad['half a zip'], $whole[0..([int]($whole.Length / 2))])
    $entries = [ordered]@{
      'two top folders'             = @{ 'other/evil.txt' = 'x' }
      'a file beside the folder'    = @{ 'evil.txt' = 'x' }
      'a path up'                   = @{ "$top/../../evil.txt" = 'x' }
      'a path up with backslashes'  = @{ "$top/..\..\evil.txt" = 'x' }
      'a path from the root'        = @{ '/evil.txt' = 'x' }
      'a path with a drive'         = @{ "$top/C:/evil.txt" = 'x' }
      'a file stream'               = @{ "$top/home/.bashrc:evil" = 'x' }
      'a link'                      = [ordered]@{ "link:$top/home/out" = '../..'; "$top/home/out/evil.txt" = 'x' }
    }
    foreach ($name in $entries.Keys) { $bad[$name] = ([Uri](New-Skeleton -Name ($name -replace ' ', '-') -More $entries[$name])).LocalPath }
    # One name in the list at the end of the zip, which is what .NET reads, and another in front of the file itself.
    $bad['two names for one file'] = Join-Path $work 'names.zip'
    $bytes = [IO.File]::ReadAllBytes(([Uri](New-Skeleton -Name 'names-source' -More @{ "$top/aa/aa/evil.txt" = 'x' })).LocalPath)
    $at = $latin1.GetString($bytes).IndexOf("$top/aa/aa/evil.txt") + $top.Length + 1
    foreach ($i in 0, 1, 3, 4) { $bytes[$at + $i] = 0x2E }
    [IO.File]::WriteAllBytes($bad['two names for one file'], $bytes)

    $number = 0
    $started = [ordered]@{}
    foreach ($name in $bad.Keys) {
      $number++
      $started[$name] = Start-Case -Dir (New-Case -Folder "bad\$number") -CoreUrl ([Uri]$bad[$name]).AbsoluteUri
    }
    foreach ($name in $bad.Keys) {
      $run = Complete-Case $started[$name]
      $dir = $run.Dir
      if ($name -eq 'two names for one file') {
        # Which of the two is used is for the program that unpacks it. Neither may leave the folder.
        Test-That "bad zip, ${name}: nothing leaves the folder" { -not (Get-ChildItem -LiteralPath $work -Filter 'evil.txt' -Recurse | Where-Object { $_.FullName -notlike "$dir\aa\*" }) }
        continue
      }
      Test-That "bad zip, ${name}: stops before Cygwin's setup" { $run.Exit -eq 1 -and -not $run.Setup -and $run.Text -match 'FAILED' }
      Test-That "bad zip, ${name}: unpacks nothing and leaves no zip" { -not (Test-Path -LiteralPath "$dir\home") -and -not (Get-ChildItem -LiteralPath "$dir\system\tmp" -Force) }
    }
    Test-That 'bad zips: nothing was written outside' {
      -not (Get-ChildItem -LiteralPath $work -Filter 'evil.txt' -Recurse | Where-Object { $_.FullName -notlike "*\bad\$number\aa\*" })
    }
    # The same, seen by the program that unpacks it, for what .NET reads another way.
    $dir = New-Case -Folder 'late'
    $text = $latin1.GetString([IO.File]::ReadAllBytes("$dir\LFTP4WIN-installer.cmd"))
    $text = $text.Insert($text.LastIndexOf("`r`ntry {`r`n"), "`r`nfunction Assert-CoreArchive { }")
    [IO.File]::WriteAllBytes("$dir\LFTP4WIN-installer.cmd", $latin1.GetBytes($text))
    foreach ($name in 'a path up', 'a path up with backslashes', 'a link', 'a file stream', 'two top folders') {
      $run = Invoke-Case -Dir $dir -CoreUrl ([Uri]$bad[$name]).AbsoluteUri
      Test-That "bad zip, ${name}: stops again before it is unpacked" { $run.Exit -eq 1 -and $run.Setup -and -not (Test-Path -LiteralPath "$dir\home") }
    }
  }

  exit [int]((Complete-Checks) -gt 0)
} finally {
  if (-not $env:LFTP4WIN_KEEP_FEATURES) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
