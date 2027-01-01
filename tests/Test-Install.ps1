#Requires -Version 5.1
<#
.SYNOPSIS
  Runs LFTP4WIN-installer.cmd into an empty folder and checks the result.

.DESCRIPTION
  Does a real install (Cygwin plus the LFTP4WIN-CORE skeleton), runs the first
  start step the launchers run, updates it with its own updater, and checks that
  what the installer and the skeleton expect from each other is in place. It
  also fails when anything outside the install folder changed: the registry,
  environment variables, scheduled tasks, shortcuts or known files in the
  user's profile. Outside.ps1 says exactly what is watched. The registry values
  the install did write are taken back at the end.

  The GitHub Actions workflow in both LFTP4WIN and LFTP4WIN-CORE runs this
  script. It can also be run by hand on Windows. It needs git on PATH when
  -CorePath is used, and internet access to download Cygwin.

.PARAMETER InstallerPath
  The installer to test. Defaults to the one in this repository.

.PARAMETER CorePath
  A local LFTP4WIN-CORE checkout to install instead of GitHub master. Tracked
  files are taken as they are on disk, committed or not. A new file is only
  included once it has been added with "git add".

.PARAMETER CoreUrl
  A zip archive URL to install instead of GitHub master, for example
  https://github.com/userdocs/LFTP4WIN-CORE/archive/some-branch.zip

.PARAMETER InstallDir
  An empty or missing folder to install into. Defaults to a new temp folder, with
  spaces and brackets in its name.

.PARAMETER Keep
  Keep the install folder when every check passes. It is always kept when a
  check fails, so it can be inspected.

.PARAMETER LockTimeoutMinutes
  Only one install test runs on a machine at a time. If another is running,
  wait this long for it to finish, then exit with code 3. Use 0 to not wait.

.EXAMPLE
  .\tests\Test-Install.ps1 -CorePath ..\LFTP4WIN-CORE
#>
[CmdletBinding()]
param(
  [string]$InstallerPath = (Join-Path $PSScriptRoot '..\LFTP4WIN-installer.cmd'),
  [string]$CorePath,
  [string]$CoreUrl,
  [string]$InstallDir,
  [switch]$Keep,
  [int]$LockTimeoutMinutes = 60
)

$ErrorActionPreference = 'Stop'

if ($CorePath -and $CoreUrl) { throw 'Use -CorePath or -CoreUrl, not both.' }

. (Join-Path $PSScriptRoot 'Common.ps1') -TestTitle 'Install test'
. (Join-Path $PSScriptRoot 'Outside.ps1')

$InstallerPath = (Resolve-Path -LiteralPath $InstallerPath).Path
$tempRoot = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }
$runId = [Guid]::NewGuid().ToString('N').Substring(0, 8)

$lock = Enter-InstallTestLock -TimeoutMinutes $LockTimeoutMinutes

# Set before anything can fail, because the clean-up at the end reads them.
$outsideBefore = $null
$installRoots = @()
# In how many places the install has been, each of which cygwin1.dll writes down.
$places = 1

try {
  # With a space and an accent, as in the name of many a Windows user, and brackets, as Windows names a second copy.
  if (-not $InstallDir) { $InstallDir = Join-Path $tempRoot "lftp4win (2) [x] t$([char]0xE9)st $runId" }
  $InstallDir = New-InstallFolder -Path $InstallDir

  # Taken with the lock held, so that no other install test is in it.
  # Cygwin setup writes the folder as it is given, cygwin1.dll where it really is.
  $installRoots = @($InstallDir, (Get-OutsideRealPath -Path $InstallDir) | ForEach-Object { Join-Path $_ 'system' })
  $outsideBefore = Get-OutsideState

  $coreZip = $null
  if ($CorePath) {
    $coreZip = Join-Path $tempRoot "lftp4win-core-$runId.zip"
    New-CoreArchive -CorePath $CorePath -Destination $coreZip
    $CoreUrl = ([Uri]$coreZip).AbsoluteUri
  }

  Write-Host "Installer : $InstallerPath"
  Write-Host "CORE      : $(if ($CoreUrl) { $CoreUrl } else { 'installer default' })"
  Write-Host "Install to: $InstallDir"
  Write-Host ''

  # ---------------------------------------------------------------------------
  # Run the installer the way a user does: from its own folder
  # ---------------------------------------------------------------------------
  Copy-Item -LiteralPath $InstallerPath -Destination $InstallDir

  # What a user can have set in Windows, and what must not steer the install. The
  # script leaves a line wherever a bash runs it.
  $outsideScript = Join-Path $tempRoot "lftp4win-outside-$runId.sh"
  $outsideRan = Join-Path $tempRoot "lftp4win-outside-$runId.txt"
  [IO.File]::WriteAllText($outsideScript, "echo `"`$0`" >> '$($outsideRan.Replace('\', '/'))'`n")
  # Nothing may make this folder. It is this run's own, because a start with a wrong HOME writes and deletes there.
  $outsideFolder = Join-Path $tempRoot "lftp4win-outside-$runId"
  $outsideSet = @{ CYGWIN = 'winsymlinks:native'; HOME = "$outsideFolder\one\home"; BASH_ENV = $outsideScript; ENV = $outsideScript }
  foreach ($name in 'XDG_CACHE_HOME', 'XDG_CONFIG_DIRS', 'XDG_CONFIG_HOME', 'XDG_DATA_DIRS', 'XDG_DATA_HOME', 'XDG_RUNTIME_DIR', 'XDG_STATE_HOME', 'LFTP_HOME', 'CURL_HOME') {
    $outsideSet[$name] = $outsideFolder
  }
  function Invoke-WithOutside {
    param([scriptblock]$Script, [hashtable]$More = @{})
    $set = $outsideSet + $More
    $saved = @{}
    foreach ($name in $set.Keys) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
    try {
      foreach ($name in $set.Keys) { Set-Item -LiteralPath "Env:$name" -Value $set[$name] }
      & $Script
    } finally {
      foreach ($name in $set.Keys) {
        if ($null -eq $saved[$name]) { Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue }
        else { Set-Item -LiteralPath "Env:$name" -Value $saved[$name] }
      }
    }
  }

  $savedCoreUrl = $env:LFTP4WIN_CORE_URL
  $savedUnattended = $env:LFTP4WIN_UNATTENDED
  $env:LFTP4WIN_UNATTENDED = '1'
  if ($CoreUrl) { $env:LFTP4WIN_CORE_URL = $CoreUrl }

  Push-Location -LiteralPath $InstallDir
  try {
    # ".\" because cmd does not look in the current folder for a bare name when
    # NoDefaultCurrentDirectoryInExePath is set.
    Invoke-WithOutside { & $env:ComSpec /d /c '.\LFTP4WIN-installer.cmd' }
    $installExit = $LASTEXITCODE
  } finally {
    Pop-Location
    $env:LFTP4WIN_CORE_URL = $savedCoreUrl
    $env:LFTP4WIN_UNATTENDED = $savedUnattended
  }

  # ---------------------------------------------------------------------------
  # Checks
  # ---------------------------------------------------------------------------
  function Get-InstallPath {
    param([string]$Relative)
    Join-Path $InstallDir $Relative
  }

  # Runs bash from the install with the same environment the launchers set.
  # Returns what bash wrote to standard output and sets $script:bashExit.
  function Invoke-InstalledBash {
    param([string[]]$BashArgs)
    $names = 'LFTP4WIN_BASE', 'LFTP4WIN_ROOT', 'PATH', 'HOME', 'SHELL', 'CHERE_INVOKING'
    $saved = @{}
    foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
    try {
      $env:LFTP4WIN_BASE = "$InstallDir\"
      $env:LFTP4WIN_ROOT = "$InstallDir\system"
      $env:PATH = "$InstallDir\system\bin"
      $env:HOME = "$InstallDir\home"
      $env:SHELL = '/bin/bash'
      # With this set, a login shell stays in the caller's folder, and the first
      # start then deletes ../docs and ../README.md there.
      $env:CHERE_INVOKING = $null
      & "$InstallDir\system\bin\bash.exe" @BashArgs
      $script:bashExit = $LASTEXITCODE
    } finally {
      # Since PowerShell 7.5, setting one to $null through .NET leaves it there, empty.
      foreach ($name in $names) {
        if ($null -eq $saved[$name]) { Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue }
        else { Set-Item -LiteralPath "Env:$name" -Value $saved[$name] }
      }
    }
  }

  # The user inside is the Windows account, and its home is the one here. ssh
  # asks for the home of the account and not for HOME. bash looks at the folder
  # itself, because a name with an accent can get lost on its way out.
  $homeProbe = 'd=$(getent passwd $(id -u) | cut -d: -f6); echo account home: $d; [[ -d $d/../system/applications ]] && echo home=here'
  function Test-AccountFile {
    param([string]$When)
    Test-That "${When}: nsswitch.conf names the home folder here" {
      [IO.File]::ReadAllText((Get-InstallPath 'system\etc\nsswitch.conf')) -ceq (Get-ExpectedAccountFile -InstallDir $InstallDir)
    }
  }
  function Test-MountTable {
    param([string]$When)
    Test-That "${When}: fstab is the one in tests/golden" {
      (Get-FileHash -LiteralPath (Get-InstallPath 'system\etc\fstab')).Hash -eq (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot 'golden\fstab')).Hash
    }
  }
  function Test-Account {
    param([string]$When)
    Test-That "${When}: no passwd and no group file" {
      -not (Test-Path -LiteralPath (Get-InstallPath 'system\etc\passwd')) -and -not (Test-Path -LiteralPath (Get-InstallPath 'system\etc\group'))
    }
    $said = @(Invoke-InstalledBash '-lc', "echo user=`$(id -un); $homeProbe")
    $said | ForEach-Object { Write-Host "       $_" }
    Test-That "${When}: the user inside is the Windows account" { $said -contains "user=$([Environment]::UserName)" }
    Test-That "${When}: the account's home is the folder's home" { $said -contains 'home=here' }
    Test-AccountFile -When $When
    Test-MountTable -When $When
  }

  # Runs the probe the way $Line starts it, and checks the environment that it finds there. It is started from
  # system\tmp: a login shell that stays in the caller's folder deletes ../docs and ../README.md at a first start.
  $entryProbe = @'
cd /etc
rm -f entry-new entry-link entry-script
echo x > entry-new; ln -s entry-new entry-link
printf '#!/bin/bash\necho yes\n' > entry-script
echo "probe-noacl=$(mount | grep -cE ' on (/|/usr/bin|/usr/lib) type [^ ]+ \(binary,noacl')"
echo "probe-script=$(./entry-script)"
echo "probe-private=$(umask 022; d=$(mktemp -d); stat -c %a "$d"; rmdir "$d")"
echo x > "$(cygpath -w /tmp)\\entry-dos"
echo "probe-cygwin=$CYGWIN"
echo "probe-shell=$SHELL"
echo "probe-path=$PATH"
echo "probe-home=$([[ -d $HOME/../system/applications ]] && echo here)"
left=
for name in "${!XDG_@}" LFTP_HOME CURL_HOME BASH_ENV ENV CHERE_INVOKING GROUP GRP; do [[ -n ${!name+set} ]] && left+=" $name"; done
echo "probe-left=$left"
'@.Replace("`r`n", "`n")
  function Test-Entry {
    param([string]$When, [string]$Line, [hashtable]$Want = @{})
    Remove-Item -LiteralPath $outsideRan -ErrorAction SilentlyContinue
    $log = Join-Path $tempRoot "lftp4win-entry-$runId.log"
    [IO.File]::WriteAllText((Get-InstallPath 'system\tmp\entry-probe.sh'), $entryProbe)
    $run = Invoke-WithOutside { Invoke-Batch -Folder (Get-InstallPath 'system\tmp') -Log $log -Line "$Line < nul" -TimeoutSeconds 120 } -More @{ CHERE_INVOKING = '1' }
    $found = @{}
    foreach ($match in [regex]::Matches($run.Text, '(?m)^probe-(\w+)=(.*?)\r?$')) { $found[$match.Groups[1].Value] = $match.Groups[2].Value.Trim() }
    $expected = [ordered]@{ noacl = '3'; script = 'yes'; private = '700'; cygwin = 'winsymlinks:sys'; shell = '/bin/bash'; path = '/usr/bin'; home = 'here'; left = '' }
    foreach ($name in $Want.Keys) { $expected[$name] = $Want[$name] }
    if (-not $found.Count) { ($run.Text -split '\r?\n') | Select-Object -Last 15 | ForEach-Object { Write-Host "       $_" } }
    foreach ($name in $expected.Keys) {
      if ($null -eq $expected[$name]) { continue }
      if ($found[$name] -cne $expected[$name]) { Write-Host "       $name is '$($found[$name])'" }
      # Worked out here, because Test-That has a $Name of its own.
      $right = $found[$name] -ceq $expected[$name]
      Test-That "${When}: $name is as it should be" { $right }
    }
    Test-That "${When}: runs no script that was set outside" { $found.Count -and -not (Test-Path -LiteralPath $outsideRan) }
    Test-That "${When}: a new file has no permissions of its own" {
      -not @((Get-Acl -LiteralPath (Get-InstallPath 'system\etc\entry-new')).Access | Where-Object { -not $_.IsInherited }).Count
    }
    # The updater downloads Cygwin's setup this way. With permissions from Cygwin, Windows would not run it.
    Test-That "${When}: nor has one in /tmp that is written by its Windows path" {
      -not @((Get-Acl -LiteralPath (Get-InstallPath 'system\tmp\entry-dos')).Access | Where-Object { -not $_.IsInherited }).Count
    }
    Test-That "${When}: a link is one that survives a copy" {
      $link = (Get-Item -LiteralPath (Get-InstallPath 'system\etc\entry-link') -Force).Attributes
      ($link -band [IO.FileAttributes]::System) -and -not ($link -band [IO.FileAttributes]::ReparsePoint)
    }
    foreach ($file in 'etc\entry-new', 'etc\entry-link', 'etc\entry-script', 'tmp\entry-dos', 'tmp\entry-probe.sh') { Remove-Item -LiteralPath (Get-InstallPath "system\$file") -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $log -ErrorAction SilentlyContinue
  }

  function Test-NoOwnPermission {
    param([string]$When)
    $own = @(Get-OwnPermissionItem -InstallDir $InstallDir)
    $own | Select-Object -First 8 | ForEach-Object { Write-Host "       $_" }
    Test-That "${When}: nothing in the install has permissions of its own ($($own.Count))" { -not $own.Count }
  }

  # The Windows task of the sync, or nothing. Asked for this way because schtasks loses accents.
  function Get-SyncTask {
    $service = New-Object -ComObject Schedule.Service
    $service.Connect()
    foreach ($task in $service.GetFolder('\').GetTasks(1)) { if ($task.Name -eq 'lftpsync') { $task.Xml } }
  }
  function Get-SyncTaskPath { ([xml](Get-SyncTask)).Task.Actions.Exec.Command }
  function Set-SyncTaskPath {
    param([string]$Path)
    $service = New-Object -ComObject Schedule.Service
    $service.Connect()
    $folder = $service.GetFolder('\')
    $definition = $folder.GetTask('lftpsync').Definition
    $definition.Actions.Item(1).Path = $Path
    $null = $folder.RegisterTaskDefinition('lftpsync', $definition, 4, $null, $null, $definition.Principal.LogonType)
  }
  function Get-SyncTaskRest { (Get-SyncTask) -replace '<Command>[^<]*</Command>' }

  # Starts the install as its launchers do, up to the window they open.
  function Start-Install {
    $script:startText = @(Invoke-InstalledBash '-li', (Get-InstallPath 'system\portable-init.sh')) -join "`n"
    Write-Host ($script:startText.Trim() -replace '(?m)^', '       ')
  }

  Write-Host ''
  Write-Host '== Installer'
  Test-That 'installer exits 0' { $installExit -eq 0 }

  Write-Host ''
  Write-Host '== Cygwin'
  $cygwinFiles = @(
    'system\bin\bash.exe'
    'system\bin\mintty.exe'
    'system\bin\lftp.exe'
    'system\bin\curl.exe'
    'system\bin\wget.exe'
    'system\bin\bsdtar.exe'
    'system\bin\ssh.exe'
    'system\bin\ssh-pageant.exe'
    'system\bin\sshpass.exe'
  )
  foreach ($file in $cygwinFiles) {
    Test-That "installed: $file" { Test-Path -LiteralPath (Get-InstallPath $file) }
  }
  Test-MountTable -When 'as installed'
  Test-That 'Cygwin setup runs no script that was set outside' { -not (Test-Path -LiteralPath $outsideRan) }
  $links = @(Get-ChildItem -LiteralPath $InstallDir -Recurse -Force -Attributes ReparsePoint)
  $links | Select-Object -First 5 | ForEach-Object { Write-Host "       $($_.FullName)" }
  Test-That 'every link is one that survives a copy' { -not $links.Count }
  Test-NoOwnPermission -When 'as installed'

  Write-Host ''
  Write-Host '== Files the installer generates'
  foreach ($file in 'LFTP4WIN-terminal.cmd', 'LFTP4WIN-updater.cmd', 'system\portable-init.sh') {
    Test-That "as in tests/golden: $file" {
      (Get-FileHash -LiteralPath (Get-InstallPath $file)).Hash -eq (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot "golden\$(Split-Path $file -Leaf)")).Hash
    }
  }
  # The installer writes this one, and then each start does.
  Test-AccountFile -When 'as installed'
  Test-That 'the updater keeps Cygwin setup out of the registry' {
    (Get-Content -LiteralPath (Get-InstallPath 'LFTP4WIN-updater.cmd') -Raw) -match '--no-write-registry \^'
  }

  Write-Host ''
  Write-Host '== LFTP4WIN-CORE skeleton'
  $coreFiles = @(
    'system\.core-installed'
    'system\.core-cleanup'
    'system\.core-update-excludes'
    'system\.core-update-requirements'
    'Double Click Me - WinSCP Startup.cmd'
    'LFTP4WIN-import.cmd'
    'home\.bashrc'
    'system\etc\lftp.conf'
    'system\scripts\lftpsync.sh'
    'system\applications\winscp\WinSCP.exe'
    'system\applications\kitty\kageant.exe'
    'system\applications\conemu\ConEmu64.exe'
  )
  foreach ($file in $coreFiles) {
    Test-That "skeleton: $file" { Test-Path -LiteralPath (Get-InstallPath $file) }
  }
  # portable-init.sh has these lines, and .core-cleanup too, because older installs run that one with a portable-init.sh of their own.
  $accountLines = [regex]::Match([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'golden\nocore\portable-init.sh')), '(?s)## Say where the home folder is.*?\n#\n(?=## )').Value
  foreach ($file in 'system\portable-init.sh', 'system\.core-cleanup') {
    Test-That "writes nsswitch.conf at each start, with the same lines: $file" {
      $accountLines -and [IO.File]::ReadAllText((Get-InstallPath $file)).Contains($accountLines)
    }
  }
  # An older install keeps its launcher, which writes a table of its own at each start.
  Test-That 'puts fstab right at each start, with the same lines: system\.core-cleanup' {
    [IO.File]::ReadAllText((Get-InstallPath 'system\.core-cleanup')).Contains([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'golden\fstab')).Trim())
  }
  # The installer resets the permissions after its run of Cygwin's setup, and a start after the runs that follow.
  Test-That 'resets permissions as the installer does: system\.core-cleanup' {
    $reset = [regex]::Match([IO.File]::ReadAllText($InstallerPath).Replace("`r`n", "`n"), '(?ms)^function Reset-Permission \{.*?^\}\n').Value
    $reset -and [IO.File]::ReadAllText((Get-InstallPath 'system\.core-cleanup')).Contains($reset)
  }
  Test-That 'the WinSCP launcher writes no fstab and sets no group' {
    [IO.File]::ReadAllText((Get-InstallPath 'Double Click Me - WinSCP Startup.cmd')) -notmatch 'fstab|\bGROUP=|\bGRP='
  }
  Test-That 'the three launchers clear the same variables' {
    $lists = foreach ($file in 'LFTP4WIN-terminal.cmd', 'LFTP4WIN-updater.cmd', 'Double Click Me - WinSCP Startup.cmd') {
      [regex]::Match([IO.File]::ReadAllText((Get-InstallPath $file)), '(?m)^for %%v in \(XDG_[^\r\n]*').Value
    }
    $lists[0] -and @($lists).Count -eq 3 -and @($lists | Select-Object -Unique).Count -eq 1
  }
  # The scheduled sync is tested below with a copy of this.
  Test-That 'the task in ConEmu.xml is as this test knows it' {
    $task = 'set CHERE_INVOKING=1 &amp; set "HOME=%ConEmuDir%\..\..\..\home" &amp; set "PATH=%ConEmuDir%\..\..\bin" &amp; '
    $line = @([IO.File]::ReadAllLines((Get-InstallPath 'system\applications\conemu\ConEmu.xml')) | Where-Object { $_.Contains("data='$task") })
    $line.Count -eq 1 -and $line[0].Contains('"%ConEmuDir%\..\..\bin\bash.exe" -li''')
  }
  # HOME would hide the user's own .gitconfig from the git in VSCode.
  Test-That 'the VSCode launcher sets no HOME' {
    [IO.File]::ReadAllText((Get-InstallPath 'help\start - vscode.cmd')) -notmatch 'HOME'
  }
  Test-That 'the WinSCP launcher sets no user name' {
    [IO.File]::ReadAllText((Get-InstallPath 'Double Click Me - WinSCP Startup.cmd')) -notmatch 'USERNAME'
  }

  Write-Host ''
  Write-Host '== Nothing left behind that should not ship'
  $unwanted = @(
    '.github'
    '.agents'
    '.claude'
    '.gemini'
    '.mcp.json'
    'AGENTS.md'
    'CLAUDE.md'
    'tools'
    '.gitattributes'
    'README.md'
    'LICENSE.txt'
    'help\troubleshooting - ownership - recycle bin.cmd'
    'docs'
    'system\.pkg-cache'
    'system\Cygwin.bat'
    'system\tmp\lftp4win_core.zip'
    'system\tmp\setup-x86_64.exe'
  )
  foreach ($file in $unwanted) {
    Test-That "absent: $file" { -not (Test-Path -LiteralPath (Get-InstallPath $file)) }
  }

  Write-Host ''
  Write-Host '== First start'
  # Both, because an installer that stops half way leaves the first without the second.
  $needed = 'system\bin\bash.exe', 'system\portable-init.sh'
  $missing = @($needed | Where-Object { -not (Test-Path -LiteralPath (Get-InstallPath $_)) })
  if (-not $missing) {
    Invoke-InstalledBash '-li', (Get-InstallPath 'system\portable-init.sh') | Out-Host
    $initExit = $script:bashExit
    Test-That 'portable-init.sh exits 0' { $initExit -eq 0 }
    Test-Account -When 'first start'

    # Its terminal is the bash of the install, and nothing sets HOME for it. The same goes for WinSCP.exe started by itself.
    $vscode = Get-InstallPath 'help\vscode-probe.cmd'
    $vscodeLog = Join-Path $tempRoot "lftp4win-vscode-$runId.log"
    $savedHome = $env:HOME
    $said = ''
    try {
      Remove-Item -LiteralPath Env:HOME -ErrorAction SilentlyContinue
      Copy-Replaced -Source (Get-InstallPath 'help\start - vscode.cmd') -Destination $vscode -Old 'start ..\system\applications\VSCode\code.exe ..\' -New "..\system\bin\bash.exe -lc `"$homeProbe; [[ `$HOME -ef `$d ]] && echo shell=here`""
      $said = (Invoke-Batch -Folder (Get-InstallPath 'help') -Log $vscodeLog -Line '.\vscode-probe.cmd < nul' -TimeoutSeconds 60).Text
    } catch {
      Write-Host "       $($_.Exception.Message)"
    } finally {
      if ($savedHome) { $env:HOME = $savedHome }
      Remove-Item -LiteralPath $vscode, $vscodeLog -ErrorAction SilentlyContinue
    }
    Test-That 'the terminal of VSCode has the home here' { ($said -split '\r?\n') -contains 'home=here' -and ($said -split '\r?\n') -contains 'shell=here' }

    # What Cygwin itself makes of a name with a space, a percent sign and an accent. The last start puts it right again.
    Invoke-InstalledBash '-lc', 'HOME=$(printf ''/x/t st 100%% \303\251''); source /.core-cleanup'
    $said = @(Invoke-InstalledBash '-lc', '[[ $(getent passwd $(id -u) | cut -d: -f6) == $(printf ''/x/t st 100%% \303\251'') ]] && echo home=same')
    Test-That 'a start in a folder with an odd name: Cygwin reads that name' { $said -contains 'home=same' }
    Invoke-InstalledBash '-lc', 'HOME=''/x/number #1''; source /.core-cleanup'
    Test-That 'a start in a folder with a # in its name: the home folder is left to HOME' {
      (Get-Content -LiteralPath (Get-InstallPath 'system\etc\nsswitch.conf')) -ccontains 'db_home: env'
    }
    # A real start, with a skeleton from before these lines: the installer may be newer than the skeleton it gets.
    $cleanup = Get-InstallPath 'system\.core-cleanup'
    $cleanupBytes = [IO.File]::ReadAllBytes($cleanup)
    try {
      if ($accountLines) { [IO.File]::WriteAllText($cleanup, [IO.File]::ReadAllText($cleanup).Replace($accountLines, '')) }
      Invoke-InstalledBash '-li', (Get-InstallPath 'system\portable-init.sh') | Out-Host
    } finally {
      [IO.File]::WriteAllBytes($cleanup, $cleanupBytes)
    }
    Test-AccountFile -When 'a start back in this folder, with an older skeleton'

    $aptCyg = Get-InstallPath 'home\bin\apt-cyg'
    $aptCygHash = '28e99c11f6e50390d3e0d3b774c46b80d586b61695b9ec08e0edd957de7ea0f6'
    Test-That 'apt-cyg in ~/bin is the version that was looked at' { (Get-FileHash -LiteralPath $aptCyg).Hash -eq $aptCygHash }

    [IO.File]::WriteAllText($aptCyg, '# mine')
    Invoke-InstalledBash '-li', (Get-InstallPath 'system\portable-init.sh') | Out-Host
    Test-That 'a later start leaves apt-cyg alone' { [IO.File]::ReadAllText($aptCyg) -eq '# mine' }

    # The start script again, but expecting another apt-cyg and with a skeleton that is not there.
    Remove-Item -LiteralPath $aptCyg
    $altered = Get-InstallPath 'system\tmp\altered-init.sh'
    $said = ''
    try {
      Copy-Replaced -Source (Get-InstallPath 'system\portable-init.sh') -Destination $altered -Old $aptCygHash -New ('0' * 64)
      Copy-Replaced -Source $altered -Destination $altered -Old 'LFTP4WIN-CORE/archive/master.zip' -New 'LFTP4WIN-CORE/archive/no-such-branch.zip'
      $env:CORE_UPDATE = 'yes'
      $said = (Invoke-InstalledBash '-lc', "source '/tmp/altered-init.sh' 2>&1") -join "`n"
    } catch {
      Write-Host "       $($_.Exception.Message)"
    } finally {
      Remove-Item -LiteralPath Env:CORE_UPDATE, $altered -ErrorAction SilentlyContinue
    }
    Test-That 'an apt-cyg that is another file is not kept' {
      $said -match 'apt-cyg could not be downloaded' -and -not (Get-ChildItem -LiteralPath (Split-Path $aptCyg) -Force)
    }
    Test-That 'a skeleton that is not there changes nothing' {
      $said -match 'LFTP4WIN CORE could not be downloaded' -and (Test-Path -LiteralPath (Get-InstallPath 'system\etc\lftp.conf')) -and -not (Get-ChildItem -LiteralPath $InstallDir -Filter 'lftp4win_core.zip' -Recurse)
    }

    $lftpVersion = (Invoke-InstalledBash '-lc', 'lftp --version') -join "`n"
    $lftpExit = $script:bashExit
    Test-That 'lftp runs from a login shell' { $lftpExit -eq 0 -and $lftpVersion -match 'LFTP' }

    Write-Host ''
    Write-Host '== What is set outside does not steer it'
    # The launchers, with the probe in place of the window they open. It is no login shell, so it finds what they set and no more.
    $window = [ordered]@{
      'LFTP4WIN-terminal.cmd'                = 'start "" "%LFTP4WIN_ROOT%\bin\mintty.exe" --nopin --title LFTP4WIN -e /bin/bash -li'
      'Double Click Me - WinSCP Startup.cmd' = 'start "" "%LFTP4WIN_ROOT%\applications\winscp\WinSCP.exe"'
    }
    $waiting = $null
    $up = Get-InstallPath 'system\tmp\entry-up'
    try {
      # As the Task Scheduler does: nothing is set but where Windows is.
      [IO.File]::WriteAllText((Get-InstallPath 'system\tmp\entry-bare.cmd'), "@for /f `"delims==`" %%a in ('set') do @if /i not `"%%a`"==`"SystemRoot`" if /i not `"%%a`"==`"ComSpec`" set `"%%a=`"`r`n@..\..\entry-probe.cmd`r`n")
      foreach ($file in $window.Keys) {
        Copy-Replaced -Source (Get-InstallPath $file) -Destination (Get-InstallPath 'entry-probe.cmd') -Old $window[$file] -New '"%LFTP4WIN_ROOT%\bin\bash.exe" /tmp/entry-probe.sh'
        Test-Entry -When $file -Line '..\..\entry-probe.cmd'
        Test-Entry -When "$file, with nothing set" -Line '.\entry-bare.cmd'
      }
      # As the task in ConEmu.xml does, which the scheduled sync uses. Nothing but that task sets anything for it.
      [IO.File]::WriteAllText((Get-InstallPath 'system\tmp\entry-sync.cmd'), "@set `"CHERE_INVOKING=1`"`r`n@set `"HOME=%~dp0..\..\home`"`r`n@set `"PATH=%~dp0..\bin`"`r`n@`"%~dp0..\bin\bash.exe`" -li /tmp/entry-probe.sh`r`n")
      Test-Entry -When 'the scheduled sync' -Line '.\entry-sync.cmd' -Want @{ path = $null; shell = $null }

      # A second start, while a program of the first one runs.
      [IO.File]::WriteAllText((Get-InstallPath 'system\tmp\entry-wait.sh'), "echo x > /tmp/entry-up`nfor ((i = 0; i < 300; i++)); do [[ -e /tmp/entry-up ]] || exit 0; sleep 0.2; done`n")
      Copy-Replaced -Source (Get-InstallPath 'LFTP4WIN-terminal.cmd') -Destination (Get-InstallPath 'entry-wait.cmd') -Old $window['LFTP4WIN-terminal.cmd'] -New '"%LFTP4WIN_ROOT%\bin\bash.exe" /tmp/entry-wait.sh'
      $waiting = Start-Batch -Folder (Get-InstallPath 'system\tmp') -Line '..\..\entry-wait.cmd < nul > nul 2>&1'
      for ($i = 0; $i -lt 300 -and -not (Test-Path -LiteralPath $up); $i++) { Start-Sleep -Milliseconds 200 }
      # Of WinSCP, which is the launcher that entry-probe.cmd is still a copy of.
      Test-Entry -When 'a second start' -Line '..\..\entry-probe.cmd'
      Test-That 'a second start: the first one was still running' { (Test-Path -LiteralPath $up) -and -not $waiting.HasExited }
    } catch {
      $reason = $_.Exception.Message
      Test-That 'the launchers are as this test knows them' { throw $reason }
    } finally {
      Remove-Item -LiteralPath $up -Force -ErrorAction SilentlyContinue
      if ($waiting -and -not $waiting.WaitForExit(30000)) { taskkill.exe /pid $waiting.Id /t /f | Out-Null }
      foreach ($file in 'entry-probe.cmd', 'entry-wait.cmd', 'system\tmp\entry-bare.cmd', 'system\tmp\entry-sync.cmd', 'system\tmp\entry-wait.sh') {
        Remove-Item -LiteralPath (Get-InstallPath $file) -Force -ErrorAction SilentlyContinue
      }
    }
    Test-MountTable -When 'after these starts'

    # What a user sets in ~/.bash_profile is theirs. Two WinSCP commands open a shell in a shell, which does not read that file again.
    $profileFile = Get-InstallPath 'home\.bash_profile'
    $profileBytes = [IO.File]::ReadAllBytes($profileFile)
    $nested = Get-InstallPath 'system\tmp\entry-nested.sh'
    try {
      [IO.File]::AppendAllText($profileFile, "`nexport LFTP_HOME=/mine XDG_CONFIG_HOME=/mine CYGWIN='winsymlinks:sys disable_pcon'`n")
      [IO.File]::WriteAllText($nested, "exec bash -ic 'echo `"kept=`$LFTP_HOME `$XDG_CONFIG_HOME `$CYGWIN`"' 2> /dev/null`n")
      $said = @(Invoke-InstalledBash '-lc', 'source /tmp/entry-nested.sh')
    } finally {
      [IO.File]::WriteAllBytes($profileFile, $profileBytes)
      Remove-Item -LiteralPath $nested -Force -ErrorAction SilentlyContinue
    }
    $said | ForEach-Object { Write-Host "       $_" }
    Test-That 'a shell in a shell keeps what the user set in ~/.bash_profile' { $said -ccontains 'kept=/mine /mine winsymlinks:sys disable_pcon' }

    Write-Host ''
    Write-Host '== Permissions'
    $placeFile = Get-InstallPath 'system\.install-place'
    Test-NoOwnPermission -When 'after these starts'
    Test-That 'the install knows where it is' { [IO.File]::ReadAllText($placeFile) -eq "$(Get-OutsideRealPath -Path $InstallDir)\system" }
    $icacls = "$env:SystemRoot\System32\icacls.exe"
    $beyond = Join-Path $tempRoot "lftp4win-beyond-$runId"
    $setupLog = Get-InstallPath 'system\var\log\setup.log.full'
    $own = [ordered]@{ plain = Get-InstallPath 'system\etc\own'; beside = Get-InstallPath 'system\usr\share\own-folder\file'; private = Get-InstallPath 'system\tmp\own'; beyond = "$beyond\sub\file" }
    function Get-Protected {
      param([string]$Name)
      (New-Object Security.AccessControl.FileSecurity $own[$Name], 'Access').AreAccessRulesProtected
    }
    try {
      foreach ($file in $own.Values) {
        $null = [IO.Directory]::CreateDirectory((Split-Path $file))
        [IO.File]::WriteAllText($file, 'x')
        & $icacls $file /inheritance:d /q | Out-Null
      }
      New-Item -ItemType Junction -Path (Get-InstallPath 'system\usr\share\own-folder\beyond') -Target $beyond | Out-Null
      Test-That 'four files have permissions of their own, for this test' { @($own.Keys | Where-Object { Get-Protected $_ }).Count -eq 4 }
      Start-Install
      Test-That 'a start does not reset permissions when setup has not run' { Get-Protected 'plain' }
      # Every run of setup writes this file at its end.
      [IO.File]::SetLastWriteTimeUtc($setupLog, [DateTime]::UtcNow)
      Start-Install
      Test-That 'the first start after a run of setup resets them' { -not (Get-Protected 'plain') }
      Test-That 'and those beside a link' { -not (Get-Protected 'beside') }
      Test-That 'but not behind a link that goes out of the install' { Get-Protected 'beyond' }
      Test-That 'and not in /tmp' { Get-Protected 'private' }
      & $icacls $own.plain /inheritance:d /q | Out-Null
      Start-Install
      Test-That 'the start after that does not do it again' { Get-Protected 'plain' }
    } finally {
      $link = Get-InstallPath 'system\usr\share\own-folder\beyond'
      if (Test-Path -LiteralPath $link) { [IO.Directory]::Delete($link) }
      Remove-Item -LiteralPath $beyond, $own.plain, $own.private, (Get-InstallPath 'system\usr\share\own-folder') -Recurse -Force -ErrorAction SilentlyContinue
    }

    Write-Host ''
    Write-Host '== Updater'
    # Update Cygwin, without its package manager, and the skeleton. The skeleton is
    # the one under test and not GitHub's, so that a kept install holds what was tested.
    $init = Get-InstallPath 'system\portable-init.sh'
    $initBytes = [IO.File]::ReadAllBytes($init)
    $zipUrl = $CoreUrl
    $zipFile = if ($CoreUrl -and ([Uri]$CoreUrl).IsFile) { ([Uri]$CoreUrl).LocalPath }
    if ($zipFile) {
      $zipUrl = 'file:///cygdrive/' + $zipFile.Substring(0, 1).ToLowerInvariant() + $zipFile.Substring(2).Replace('\', '/')
      # The first of the two is the skeleton's.
      Copy-Replaced -Source $init -Destination $init -Old '--proto =https' -New '--proto =file' -Expected 2
    }
    if ($zipUrl) {
      Copy-Replaced -Source $init -Destination $init -Old 'https://github.com/userdocs/LFTP4WIN-CORE/archive/master.zip' -New $zipUrl
    }
    # Every update brings this one back. It is only looked at: it must never be run here.
    $fromCore = Get-InstallPath 'system\scripts\lftpsync.sh'
    Test-That 'the skeleton has the file that the update has to bring back' { Test-Path -LiteralPath $fromCore }
    Remove-Item -LiteralPath $fromCore -ErrorAction SilentlyContinue

    $answers = Join-Path $tempRoot "lftp4win-answers-$runId.txt"
    $updateLog = Join-Path $tempRoot "lftp4win-update-$runId.log"
    [IO.File]::WriteAllText($answers, "y`r`nn`r`nn`r`n")
    Remove-Item -LiteralPath $outsideRan -ErrorAction SilentlyContinue
    $update = Invoke-WithOutside { Invoke-Batch -Folder $InstallDir -Log $updateLog -Line ".\LFTP4WIN-updater.cmd < `"$answers`"" -TimeoutSeconds 900 }
    Test-That 'the updater runs no script that was set outside' { -not (Test-Path -LiteralPath $outsideRan) }
    Test-That 'the updater ends with exit code 0' { $update.Exit -eq 0 -and $update.Text -match 'update completed successfully' }
    Test-That 'the updater finds the setup program signed by Cygwin' { $update.Text -match 'signed by Cygwin' }
    Test-That 'the updater leaves no setup program' { -not (Get-ChildItem -LiteralPath (Get-InstallPath 'system\tmp') -Filter 'setup*' -Force) }
    Test-That 'the updater unpacked the skeleton' { Test-Path -LiteralPath $fromCore }
    $lftpVersion = (Invoke-InstalledBash '-lc', 'lftp --version') -join "`n"
    Test-That 'lftp runs after the update' { $lftpVersion -match 'LFTP' }
    Test-Account -When 'after the update'
    if ($update.Exit -ne 0) { ($update.Text -split '\r?\n') | Select-Object -Last 25 | ForEach-Object { Write-Host "       $_" } }
    Remove-Item -LiteralPath $answers, $updateLog -ErrorAction SilentlyContinue
    # The updater also fetches the installer from GitHub.
    [IO.File]::WriteAllBytes($init, $initBytes)
    Copy-Item -LiteralPath $InstallerPath -Destination (Get-InstallPath 'LFTP4WIN-installer.cmd') -Force

    Start-Install
    Test-NoOwnPermission -When 'after the update and a start'

    Write-Host ''
    Write-Host '== The scheduled sync, and moving the folder'
    # The task is a real one on a runner of GitHub only. On a PC none is made, and none is changed.
    $withTask = $env:GITHUB_ACTIONS -and -not (Get-SyncTask)
    if (-not $withTask) { Write-Host 'SKIP  the Windows task, which is tested on GitHub only' }
    $extension = Get-InstallPath 'system\applications\winscp\winscp_lftpsync_setup.WinSCPextension.sh'
    $syncConfig = Get-InstallPath 'system\scripts\lftpsync-config.sh'
    $syncFolder = Get-InstallPath 'system\tmp\sync'
    $elsewhere = Join-Path $tempRoot "lftp4win-sync-$runId"
    $schedule = (Get-Date).AddHours(12).ToString('HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    # What the WinSCP command "lftpsync setup" does for this folder.
    function Invoke-SyncSetup {
      param([string]$Folder)
      $session = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('sftp://me:secret@sync.invalid/'))
      Invoke-InstalledBash '-li', "$syncFolder\$(Split-Path $extension -Leaf)", 'me', 'sync.invalid', '22', $session, '/remote', $Folder, '5', '5', '-c', 'MONTHLY', $schedule | Out-Null
    }
    # Whether the sync would write into this folder, when it is started in home as ConEmu does.
    function Test-SyncFolder {
      param([string]$Folder)
      $env:TEST_FOLDER = $Folder
      try { @(Invoke-InstalledBash '-lc', 'source /scripts/lftpsync-config.sh; [[ -n $local_dir && "$local_dir/" -ef "$(cygpath -u "$TEST_FOLDER")" ]] && echo folder=same') -contains 'folder=same' }
      finally { Remove-Item -LiteralPath Env:TEST_FOLDER }
    }
    # Gives the folder another name, as a user does.
    function Get-MovedName { param([string]$Name) Join-Path (Split-Path $InstallDir) "$Name $runId" }
    $configBytes = [IO.File]::ReadAllBytes($syncConfig)
    try {
      $null = [IO.Directory]::CreateDirectory($syncFolder)
      # Under its own name, because the functions it uses look at that.
      if ($withTask) { Copy-Item -LiteralPath $extension -Destination $syncFolder }
      else { Copy-Replaced -Source $extension -Destination "$syncFolder\$(Split-Path $extension -Leaf)" -Old '/cygdrive/c/Windows/System32/SchTasks /Create' -New ': /Create' }

      $inside = 'downloads', "downloads\it's [1] & m$([char]0xE9) (2)"
      foreach ($folder in @($inside | ForEach-Object { Get-InstallPath $_ }) + "$elsewhere\it's m$([char]0xE9)") {
        $null = [IO.Directory]::CreateDirectory($folder)
        Invoke-SyncSetup -Folder $folder
        $line = [IO.File]::ReadAllLines($syncConfig) | Where-Object { $_ -like 'local_dir=*' }
        Write-Host "       $line"
        $isInside = $folder.StartsWith("$InstallDir\")
        Test-That "the sync writes into $(if ($isInside) { 'the install' } else { 'a folder elsewhere' }): $(Split-Path $folder -Leaf)" { Test-SyncFolder -Folder $folder }
        Test-That "and $(if ($isInside) { 'does not name the install' } else { 'names it in full' })" { $line -and ($line -match '/cygdrive/') -eq (-not $isInside) }
      }
      $null = [IO.Directory]::CreateDirectory("$elsewhere\system\scripts")

      # As an older version stored it.
      $unix = "/cygdrive/$($InstallDir.Substring(0, 1).ToLowerInvariant())$($InstallDir.Substring(2).Replace('\', '/'))"
      [IO.File]::WriteAllText($syncConfig, [Text.Encoding]::UTF8.GetString($configBytes).Replace("local_dir=''", "local_dir='$unix/downloads/it'\''s [1] & m$([char]0xE9) (2)/'"))
      if ($withTask) {
        $taskRest = Get-SyncTaskRest
        Test-That 'the task runs the sync of this install' { (Get-SyncTaskPath) -eq "`"$(Get-InstallPath 'system\scripts\lftpsync.cmd')`"" }
      }

      $firstDir = $InstallDir
      foreach ($name in "moved (3) [y] m$([char]0xF3)ved", $null) {
        $to = if ($name) { Get-MovedName -Name $name } else { $firstDir }
        $when = if ($name) { 'moved' } else { 'moved back' }
        Write-Host "-- $when to $to"
        [IO.Directory]::Move($InstallDir, $to)
        $InstallDir = $to
        if ($name) { $places++ }
        $installRoots += @($InstallDir, (Get-OutsideRealPath -Path $InstallDir) | ForEach-Object { Join-Path $_ 'system' })
        $placeFile = Get-InstallPath 'system\.install-place'
        $cleanup = Get-InstallPath 'system\.core-cleanup'
        $syncConfig = Get-InstallPath 'system\scripts\lftpsync-config.sh'
        $syncCommand = "`"$(Get-InstallPath 'system\scripts\lftpsync.cmd')`""

        if ($withTask -and -not $name) {
          # A start that cannot change the task says so, and the next one tries again.
          $bytes = [IO.File]::ReadAllBytes($cleanup)
          $was = Get-SyncTaskPath
          try {
            Copy-Replaced -Source $cleanup -Destination $cleanup -Old '$folder.RegisterTaskDefinition(' -New '$folder.NoSuchMethod('
            Start-Install
            $startExit = $script:bashExit
            Test-That 'a task that cannot be changed does not stop a start' { $startExit -eq 0 -and $script:startText -match 'lftpsync task' -and (Get-SyncTaskPath) -eq $was }
          } catch {
            $reason = $_.Exception.Message
            Test-That 'a task that cannot be changed does not stop a start' { throw $reason }
          } finally {
            [IO.File]::WriteAllBytes($cleanup, $bytes)
          }
        }
        Start-Install
        $startExit = $script:bashExit
        Test-That "${when}: starts" { $startExit -eq 0 }
        Test-Account -When $when
        $env:TEST_FOLDER = $InstallDir
        $said = @(Invoke-InstalledBash '-lc', 'lftp --version | head -n 1; [[ "$(cygpath -w /)" == "$TEST_FOLDER\\system" ]] && echo root=here')
        Remove-Item -LiteralPath Env:TEST_FOLDER
        Test-That "${when}: lftp runs, and the root is here" { $said -match '^LFTP' -and $said -contains 'root=here' }
        Test-NoOwnPermission -When $when
        Test-That "${when}: the install knows where it is" { [IO.File]::ReadAllText($placeFile) -eq "$(Get-OutsideRealPath -Path $InstallDir)\system" }
        Test-That "${when}: the sync writes into the install" { Test-SyncFolder -Folder (Get-InstallPath $inside[1]) }
        if ($withTask) {
          Test-That "${when}: the task runs the sync of this folder" { (Get-SyncTaskPath) -eq $syncCommand }
          Test-That "${when}: the rest of the task is as it was" { (Get-SyncTaskRest) -ceq $taskRest }
        }
      }

      if ($withTask) {
        # A copy of an install, or a second one, whose files are still there.
        [IO.File]::WriteAllText("$elsewhere\system\scripts\lftpsync.cmd", 'rem')
        Set-SyncTaskPath -Path "`"$elsewhere\system\scripts\lftpsync.cmd`""
        $was = Get-SyncTaskPath
        foreach ($case in ([ordered]@{ 'the folder it came from is still there' = "$elsewhere\system"; 'it names a folder that was never this one' = "$elsewhere\other\system" }).GetEnumerator()) {
          if ($case.Key -match 'never') { Remove-Item -LiteralPath "$elsewhere\system\scripts\lftpsync.cmd" }
          [IO.File]::WriteAllText($placeFile, $case.Value)
          Start-Install
          Test-That "the task is left alone when $($case.Key)" { $was -and (Get-SyncTaskPath) -eq $was }
        }
      }
    } catch {
      $reason = "$($_.Exception.Message) $($_.ScriptStackTrace)"
      Test-That 'the sync and the move can be tested' { throw $reason }
    } finally {
      if ($withTask -and (Get-SyncTask)) { & "$env:SystemRoot\System32\schtasks.exe" /Delete /TN lftpsync /F | Out-Null }
      [IO.File]::WriteAllBytes((Get-InstallPath 'system\scripts\lftpsync-config.sh'), $configBytes)
      Remove-Item -LiteralPath (Get-InstallPath 'system\tmp\sync'), $elsewhere -Recurse -Force -ErrorAction SilentlyContinue
    }

    Write-Host ''
    Write-Host '== The ownership helper'
    $file = Get-InstallPath 'keys\own'
    $null = [IO.Directory]::CreateDirectory((Split-Path $file))
    [IO.File]::WriteAllText($file, 'x')
    & $icacls $file /inheritance:d /q | Out-Null
    $helperLog = Join-Path $tempRoot "lftp4win-helper-$runId.log"
    Invoke-Batch -Folder (Get-InstallPath 'help') -Log $helperLog -Line '".\troubleshooting - ownership.cmd" < nul' -TimeoutSeconds 300 | Out-Null
    Test-That 'the ownership helper resets the permissions in this folder' { -not (New-Object Security.AccessControl.FileSecurity $file, 'Access').AreAccessRulesProtected }
    Remove-Item -LiteralPath $file, $helperLog -Force -ErrorAction SilentlyContinue
  } else {
    Test-That 'bash and the start script are there, to run the first start and the updater' { throw "missing: $missing" }
  }

  Write-Host ''
  Write-Host '== Nothing changed outside the folder'
  # One failed check for each difference, so that a change somebody else made
  # to this PC meanwhile can be told from one the install made.
  $outsideAfter = Get-OutsideState
  # Cygwin always writes this one, so not seeing it means looking in the wrong place.
  Test-That 'outside: the value Cygwin always writes is seen' {
    @($outsideAfter.Keys | Where-Object {
      $_ -match '\\Cygwin\\Installations\\' -and (Test-OutsideRoot -Data ($outsideAfter[$_] -replace '^String:') -Root $installRoots)
    }).Count -gt 0
  }
  $outsideChanges = @(Compare-OutsideState -Before $outsideBefore -After $outsideAfter -AllowedInstallRoot $installRoots -AllowedPlaces $places)
  foreach ($change in $outsideChanges) { Test-That "outside: $change" { $false } }
  if (-not $outsideChanges.Count) { Test-That 'outside: nothing changed' { $true } }

  Test-That 'nothing was written where the variables set outside point' { -not (Test-Path -LiteralPath $outsideFolder) }
  $failed = Complete-Checks

  if ($coreZip) { Remove-Item -LiteralPath $coreZip -Force -ErrorAction SilentlyContinue }
  Remove-Item -LiteralPath $outsideScript, $outsideRan, $outsideFolder -Recurse -Force -ErrorAction SilentlyContinue

  if ($failed) {
    Write-Host "Install kept for inspection: $InstallDir"
    exit 1
  }

  if (-not $Keep) {
    try {
      Remove-Item -LiteralPath $InstallDir -Recurse -Force
    } catch {
      Write-Warning "Could not remove ${InstallDir}: $($_.Exception.Message)"
    }
  }
  exit 0
} finally {
  try {
    Restore-OutsideRegistry -Before $outsideBefore -InstallRoot $installRoots | ForEach-Object { Write-Host "Registry: $_" }
  } finally {
    $lock.Dispose()
  }
}
