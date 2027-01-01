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
  the install did write are taken back at the end. On GitHub only, it also makes
  a real scheduled task, and runs the two helpers that remove an install.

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
  # With a space and an accent, as in the name of many a Windows user, a quote, as in O'Brien, and brackets, as Windows names a second copy.
  if (-not $InstallDir) { $InstallDir = Join-Path $tempRoot "lftp4win (2) [x] it's t$([char]0xE9)st $runId" }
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
      # With this set, a login shell stays in the caller's folder.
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
  # system\tmp, because a login shell can stay in the caller's folder.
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
  Test-NoOwnPermission -When 'as installed' -InstallDir $InstallDir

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
  # 'start' takes a first argument in quotes for the title of the window.
  Test-That 'no launcher starts its program as a window title' {
    $files = @(Get-ChildItem -LiteralPath $InstallDir, (Get-InstallPath 'automation'), (Get-InstallPath 'help'), (Get-InstallPath 'system\scripts') -Filter '*.cmd' -File)
    $wrong = @($files | Where-Object { [IO.File]::ReadAllText($_.FullName) -match '(?im)^\s*@?start\s+"[^"\r\n]' })
    if ($wrong) { Write-Host "  $($wrong.Name -join ', ')" }
    $files.Count -ge 10 -and -not $wrong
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
    '.gitignore'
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
    # The user's own .bash_profile goes to a folder of theirs. What is in that folder and beside it is theirs too.
    $theirs = Join-Path $tempRoot "lftp4win-theirs-$runId"
    $site = Join-Path $theirs 'site'
    foreach ($folder in $site, "$theirs\docs", (Get-InstallPath 'docs')) { $null = [IO.Directory]::CreateDirectory($folder) }
    $theirFiles = @('.gitattributes', 'README.md', 'LICENSE.txt' | ForEach-Object { "$site\$_"; "$theirs\$_" }) + "$theirs\docs\mine.txt"
    foreach ($file in $theirFiles) { [IO.File]::WriteAllText($file, 'mine') }
    # What an update leaves in the install itself.
    [IO.File]::WriteAllText((Get-InstallPath 'docs\left.md'), 'left')
    [IO.File]::WriteAllText((Get-InstallPath 'README.md'), 'left')
    $homeReadme = Get-InstallPath 'home\README.md'
    Test-That 'the skeleton has a README.md in home, for this test' { Test-Path -LiteralPath $homeReadme }
    $profileFile = Get-InstallPath 'home\.bash_profile'
    $profileBytes = [IO.File]::ReadAllBytes($profileFile)
    try {
      [IO.File]::AppendAllText($profileFile, "`ncd `"`$(cygpath -u '$site')`" && echo went=there`n")
      Copy-Replaced -Source (Get-InstallPath 'system\portable-init.sh') -Destination $altered -Old $aptCygHash -New ('0' * 64)
      Copy-Replaced -Source $altered -Destination $altered -Old 'LFTP4WIN-CORE/archive/master.zip' -New 'LFTP4WIN-CORE/archive/no-such-branch.zip'
      $env:CORE_UPDATE = 'yes'
      $said = (Invoke-InstalledBash '-lc', "source '/tmp/altered-init.sh' 2>&1") -join "`n"
    } catch {
      Write-Host "       $($_.Exception.Message)"
    } finally {
      Remove-Item -LiteralPath Env:CORE_UPDATE, $altered -ErrorAction SilentlyContinue
      [IO.File]::WriteAllBytes($profileFile, $profileBytes)
    }
    $lost = @($theirFiles | Where-Object { -not (Test-Path -LiteralPath $_) })
    $lost | ForEach-Object { Write-Host "       gone: $_" }
    Test-That 'a start deletes nothing outside the install, wherever the user''s own files for bash go' { $said -match 'went=there' -and -not $lost }
    Test-That 'and still what an update leaves in the install' { -not (Test-Path -LiteralPath (Get-InstallPath 'docs')) -and -not (Test-Path -LiteralPath (Get-InstallPath 'README.md')) }
    # When system is a link to another place, Cygwin names that place, and what is beside it is not the install's.
    $env:TEST_FOLDER = "$theirs\system".Replace('\', '/')
    $null = Invoke-InstalledBash '-lc', 'cygpath() { if [[ "$*" == "-m /" ]]; then echo "$TEST_FOLDER"; else command cygpath "$@"; fi; }; source /.core-cleanup'
    Remove-Item -LiteralPath Env:TEST_FOLDER
    Test-That 'nor beside the place that system is a link to' { $script:bashExit -eq 0 -and -not ($theirFiles | Where-Object { -not (Test-Path -LiteralPath $_) }) }
    Remove-Item -LiteralPath $theirs -Recurse -Force -ErrorAction SilentlyContinue
    Test-That 'an apt-cyg that is another file is not kept' {
      $said -match 'apt-cyg could not be downloaded' -and -not (Get-ChildItem -LiteralPath (Split-Path $aptCyg) -Force)
    }
    # The sync gives lftp what is in its settings, also when that is nothing. The documents say what comes of it.
    # The 0 after it shows that lftp got these lines at all.
    $lftpSaid = @(Invoke-InstalledBash '-lc', 'printf ''set mirror:parallel-transfer-count \x22\x22\nset mirror:use-pget-n \x22\x22\nset -a\nset mirror:parallel-transfer-count 0\nset mirror:use-pget-n 0\nset -a\nquit\n'' | timeout 20 lftp 2>&1 | grep -E ''^set mirror:(parallel-transfer-count|use-pget-n) ''')
    $lftpConf = @([IO.File]::ReadAllLines((Get-InstallPath 'system\etc\lftp.conf')) -match '^set mirror:(parallel-transfer-count|use-pget-n) ')
    $lftpZero = 'set mirror:parallel-transfer-count 0', 'set mirror:use-pget-n 0'
    $lftpSaid | ForEach-Object { Write-Host "       $_" }
    Test-That 'an empty setting of the sync leaves lftp.conf as it is, and 0 does not' { $lftpConf.Count -eq 2 -and ($lftpSaid -join "`n") -ceq ((@($lftpConf | Sort-Object) + $lftpZero) -join "`n") }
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
    $cleanup = Get-InstallPath 'system\.core-cleanup'
    Test-NoOwnPermission -When 'after these starts' -InstallDir $InstallDir
    Test-That 'the install knows where it is' { [IO.File]::ReadAllText($placeFile) -eq "$(Get-OutsideRealPath -Path $InstallDir)\system" }
    $icacls = "$env:SystemRoot\System32\icacls.exe"
    $beyond = Join-Path $tempRoot "lftp4win-beyond-$runId"
    $setupLog = Get-InstallPath 'system\var\log\setup.log.full'
    $share = Get-InstallPath 'system\usr\share'
    $plain = Get-InstallPath 'system\etc\own'
    $own = @($plain, "$share\own-folder\file", (Get-InstallPath 'system\tmp\own'), "$beyond\sub\file")
    $link = "$share\own-folder\beyond"
    try {
      foreach ($file in $own) {
        $null = [IO.Directory]::CreateDirectory((Split-Path $file))
        [IO.File]::WriteAllText($file, 'x')
        Set-OwnPermission $file
      }
      New-Item -ItemType Junction -Path $link -Target $beyond | Out-Null
      Test-That 'four files have permissions of their own, for this test' { @($own | Where-Object { Test-OwnPermission $_ }).Count -eq 4 }
      Start-Install
      Test-That 'a start does not reset permissions when setup has not run' { Test-OwnPermission $plain }
      # Every run of setup writes this file at its end.
      [IO.File]::SetLastWriteTimeUtc($setupLog, [DateTime]::UtcNow)
      $bytes = [IO.File]::ReadAllBytes($cleanup)
      try {
        Copy-Replaced -Source $cleanup -Destination $cleanup -Old "`nexit `$result`n" -New "`nexit 1`n"
        Copy-Replaced -Source $cleanup -Destination $cleanup -Old 'if ($env:LFTP4WIN_RESET ' -New 'if ($false '
        Start-Install
        $startExit = $script:bashExit
        Test-That 'a start that cannot use PowerShell says so and goes on' { $startExit -eq 0 -and $script:startText -match 'next start tries again' -and (Test-OwnPermission $plain) }
      } catch {
        $reason = $_.Exception.Message
        Test-That 'a start that cannot use PowerShell says so and goes on' { throw $reason }
      } finally {
        [IO.File]::WriteAllBytes($cleanup, $bytes)
      }
      Start-Install
      Test-That 'the first start after a run of setup that can, resets them' { -not (Test-OwnPermission $plain) }
      Test-That 'and those beside a link' { -not (Test-OwnPermission $own[1]) }
      Test-That 'but not in /tmp' { Test-OwnPermission $own[2] }
      Test-That 'and not behind a link that goes out of the install' { Test-OwnPermission $own[3] }
      Set-OwnPermission $plain
      Start-Install
      Test-That 'the start after that does not do it again' { Test-OwnPermission $plain }
    } finally {
      if (Test-Path -LiteralPath $link) { [IO.Directory]::Delete($link) }
      Remove-Item -LiteralPath $beyond, $plain, $own[2], "$share\own-folder" -Recurse -Force -ErrorAction SilentlyContinue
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
    Test-That 'an update leaves README.md in home' { Test-Path -LiteralPath $homeReadme }
    # The updater also fetches the installer from GitHub.
    [IO.File]::WriteAllBytes($init, $initBytes)
    Copy-Item -LiteralPath $InstallerPath -Destination (Get-InstallPath 'LFTP4WIN-installer.cmd') -Force

    Start-Install
    Test-NoOwnPermission -When 'after the update and a start' -InstallDir $InstallDir
    # An install lacks a package that apt-cyg needs. An update of Cygwin adds it, as README.md says.
    $aptSaid = (Invoke-InstalledBash '-lic', 'apt-cyg --version 2>&1; echo "apt-exit=$?"') -join "`n"
    Write-Host "       $($aptSaid -replace '\r?\n', "`n       ")"
    Test-That 'apt-cyg runs after the update' { $aptSaid -match 'apt-exit=0' }

    Write-Host ''
    Write-Host '== The scheduled sync, and moving the folder'
    # The task is a real one on a runner of GitHub only. On a PC none is made, and none is changed.
    $withTask = $env:GITHUB_ACTIONS -and -not (Get-SyncTask)
    if (-not $withTask) { Write-Host 'SKIP  the Windows task, which is tested on GitHub only' }
    $extension = Get-InstallPath 'system\applications\winscp\winscp_lftpsync_setup.WinSCPextension.sh'
    $syncConfig = Get-InstallPath 'system\scripts\lftpsync-config.sh'
    $syncFolder = Get-InstallPath 'system\tmp\sync'
    $elsewhere = Join-Path $tempRoot "lftp4win-sync-$runId"
    $syncTime = (Get-Date).AddHours(12).ToString('HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    # What the WinSCP command "lftpsync setup" does for this folder.
    function Invoke-SyncSetup {
      param([string]$Folder, [string]$From = $syncFolder, [string]$Schedule = 'MONTHLY', [string]$Reset = '')
      $session = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('sftp://me:secret@sync.invalid/'))
      $said = @(Invoke-InstalledBash '-li', "$From\$(Split-Path $extension -Leaf)", 'me', 'sync.invalid', '22', $session, '/remote', $Folder, '5', '5', '-c', $Schedule, $syncTime, $Reset) -join "`n"
      $said
    }
    # Whether the sync would write into this folder, when it is started in home as ConEmu does.
    function Test-SyncFolder {
      param([string]$Folder)
      $env:TEST_FOLDER = $Folder
      try { @(Invoke-InstalledBash '-lc', 'source /scripts/lftpsync-config.sh; [[ -n $local_dir && "$local_dir/" -ef "$(cygpath -u "$TEST_FOLDER")" ]] && echo folder=same') -contains 'folder=same' }
      finally { Remove-Item -LiteralPath Env:TEST_FOLDER }
    }
    $configBytes = [IO.File]::ReadAllBytes($syncConfig)
    $cleanupBytes = [IO.File]::ReadAllBytes($cleanup)
    try {
      $null = [IO.Directory]::CreateDirectory("$syncFolder\root")
      # Under its own name, because the functions it uses look at that.
      if ($withTask) { Copy-Item -LiteralPath $extension -Destination $syncFolder }
      else { Copy-Replaced -Source $extension -Destination "$syncFolder\$(Split-Path $extension -Leaf)" -Old '"$schtasks" /Create' -New ': /Create' }
      # Nor may a start change one that names this folder, when somebody chose it with -InstallDir.
      if (-not $withTask) { Copy-Replaced -Source $cleanup -Destination $cleanup -Old '$folder.RegisterTaskDefinition(' -New '$folder.NoSuchMethod(' }

      $inside = 'downloads', "downloads\it's [1] & m$([char]0xE9) (2)"
      foreach ($folder in @($inside | ForEach-Object { Get-InstallPath $_ }) + "$elsewhere\it's m$([char]0xE9)") {
        $null = [IO.Directory]::CreateDirectory($folder)
        $null = Invoke-SyncSetup -Folder $folder
        $line = [IO.File]::ReadAllLines($syncConfig) | Where-Object { $_ -like 'local_dir=*' }
        Write-Host "       $line"
        $isInside = $folder.StartsWith("$InstallDir\")
        Test-That "the sync writes into $(if ($isInside) { 'the install' } else { 'a folder elsewhere' }): $(Split-Path $folder -Leaf)" { Test-SyncFolder -Folder $folder }
        Test-That "and $(if ($isInside) { 'does not name the install' } else { 'names it in full' })" { $line -and ($line -match '/cygdrive/') -eq (-not $isInside) }
      }
      $null = [IO.Directory]::CreateDirectory("$elsewhere\system\scripts")

      # As an older version stored it.
      $unix = "/cygdrive/$($InstallDir.Substring(0, 1).ToLowerInvariant())$($InstallDir.Substring(2).Replace('\', '/'))".Replace("'", "'\''")
      [IO.File]::WriteAllText($syncConfig, [Text.Encoding]::UTF8.GetString($configBytes).Replace("local_dir=''", "local_dir='$unix/downloads/it'\''s [1] & m$([char]0xE9) (2)/'"))
      if ($withTask) {
        $taskRest = Get-SyncTaskRest
        Test-That 'the task runs the sync of this install' { (Get-SyncTaskPath) -eq "`"$(Get-InstallPath 'system\scripts\lftpsync.cmd')`"" }
      }

      $firstDir = $InstallDir
      foreach ($name in "moved (3) [y] m$([char]0xF3)ved", $null) {
        $to = if ($name) { Join-Path (Split-Path $InstallDir) "$name $runId" } else { $firstDir }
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
        Test-NoOwnPermission -When $when -InstallDir $InstallDir
        Test-That "${when}: the install knows where it is" { [IO.File]::ReadAllText($placeFile) -eq "$(Get-OutsideRealPath -Path $InstallDir)\system" }
        Test-That "${when}: the sync writes into the install" { Test-SyncFolder -Folder (Get-InstallPath $inside[1]) }
        if ($withTask) {
          Test-That "${when}: the task runs the sync of this folder" { (Get-SyncTaskPath) -eq $syncCommand }
          Test-That "${when}: the start says that the task moved along" { $script:startText -match 'lftpsync task now runs' }
          Test-That "${when}: the rest of the task is as it was" { (Get-SyncTaskRest) -ceq $taskRest }
        }
      }

      # The same start, for places that this install never was in.
      $gone = 'X:\system'
      $here = "$(Get-OutsideRealPath -Path $InstallDir)\system"
      function Set-StoredFolder {
        param([string]$Folder)
        [IO.File]::WriteAllText($syncConfig, [Text.Encoding]::UTF8.GetString($configBytes).Replace("local_dir=''", "local_dir='$Folder'"))
      }
      function Get-StoredFolder { [IO.File]::ReadAllLines($syncConfig) | Where-Object { $_ -like 'local_dir=*' } }
      if ($withTask) {
        # A copy of an install, or a second one, whose files are still there.
        [IO.File]::WriteAllText("$elsewhere\system\scripts\lftpsync.cmd", 'rem')
        $cases = @(
          @{ Why = 'the folder it came from is still there'; Place = "$elsewhere\system"; Task = "$elsewhere\system" }
          @{ Why = 'it names a folder that was never this one'; Place = "$elsewhere\other\system"; Task = "$elsewhere\third\system" }
          @{ Why = 'the drive it was on is not there'; Place = $gone; Task = $gone }
        )
        foreach ($case in $cases) {
          Set-SyncTaskPath -Path "`"$($case.Task)\scripts\lftpsync.cmd`""
          $was = Get-SyncTaskPath
          [IO.File]::WriteAllText($placeFile, $case.Place)
          Start-Install
          Test-That "the task is left alone when $($case.Why)" {
            $was -match 'lftpsync\.cmd' -and (Get-SyncTaskPath) -eq $was -and $script:startText -notmatch 'next start' -and [IO.File]::ReadAllText($placeFile) -eq $here
          }
        }
      }

      if ($withTask) {
        # Somebody who is no administrator may only have a task at their own logon, so the task has to name them.
        $said = Invoke-SyncSetup -Folder (Get-InstallPath 'downloads') -Schedule 'ONLOGON'
        $trigger = ([xml](Get-SyncTask)).Task.Triggers.LogonTrigger
        Write-Host "       at the logon of [$($trigger.UserId)]: $(Get-SyncTaskPath)"
        Test-That 'the sync can run at each logon, of this user only' { $trigger.UserId -and (Get-SyncTaskPath) -eq "`"$(Get-InstallPath 'system\scripts\lftpsync.cmd')`"" -and $said -match 'task has been created' }
        Test-That 'and no file of that is left' { -not (Get-ChildItem -LiteralPath (Get-InstallPath 'system\tmp') -Filter '*.xml' -Force) }
        $said = Invoke-SyncSetup -Folder (Get-InstallPath 'downloads') -Schedule 'NEVER'
        Test-That 'a task that Windows refuses is not called created' { $said -notmatch 'has been created' -and $said -match 'not create' }
        $said = Invoke-SyncSetup -Folder (Get-InstallPath 'downloads') -Reset 'reset'
        Test-That 'the reset removes the task' { -not (Get-SyncTask) -and $said -match 'has been removed' }
        $said = Invoke-SyncSetup -Folder (Get-InstallPath 'downloads') -Reset 'reset'
        Test-That 'without one it says what Windows shows, which may not be all' { $said -match 'Windows shows no' }
      }
      Test-That 'the sync setup finds the task tool on any drive' { [IO.File]::ReadAllText($extension) -notmatch '/cygdrive/[a-z]/' }

      # At the root of a drive, most of the folders there are not of the install.
      foreach ($case in @{ Folder = '/cygdrive/x/Films/'; Moves = $false }, @{ Folder = '/cygdrive/x/downloads/Films/'; Moves = $true }) {
        Set-StoredFolder $case.Folder
        [IO.File]::WriteAllText($placeFile, $gone)
        Start-Install
        Test-That "moved from the root of a drive: $($case.Folder) $(if ($case.Moves) { 'moves along' } else { 'stays' })" {
          (Get-StoredFolder) -ceq $(if ($case.Moves) { "local_dir=''`"`$HOME`"'/../downloads/Films/'" } else { "local_dir='$($case.Folder)'" })
        }
      }
      $atRoot = "$syncFolder\root\$(Split-Path $extension -Leaf)"
      Copy-Replaced -Source $extension -Destination $atRoot -Old '$(cygpath -m /)' -New 'X:/system'
      Copy-Replaced -Source $atRoot -Destination $atRoot -Old '"$schtasks" /Create' -New ': /Create'
      foreach ($case in @{ Folder = 'X:\Films'; Want = "local_dir='/cygdrive/x/Films/'" }, @{ Folder = 'X:\downloads\Films'; Want = "local_dir=''`"`$HOME`"'/../downloads/Films/'" }) {
        $null = Invoke-SyncSetup -Folder $case.Folder -From "$syncFolder\root"
        Test-That "set up at the root of a drive: $($case.Folder)" { (Get-StoredFolder) -ceq $case.Want }
      }

      # The settings hold a password, so they may not get lost when the new ones cannot be written.
      $bytes = [IO.File]::ReadAllBytes($cleanup)
      Set-StoredFolder '/cygdrive/x/downloads/'
      $was = [IO.File]::ReadAllText($syncConfig)
      [IO.File]::WriteAllText($placeFile, $gone)
      try {
        Copy-Replaced -Source $cleanup -Destination $cleanup -Old 'mv -f "$new" "$file"' -New 'false'
        Start-Install
        $startExit = $script:bashExit
        Test-That 'settings that cannot be written stay as they are, and the start says so' {
          $startExit -eq 0 -and $script:startText -match 'next start tries again' -and [IO.File]::ReadAllText($syncConfig) -ceq $was -and
          -not (Get-ChildItem -LiteralPath (Split-Path $syncConfig) -Filter '*.new')
        }
      } finally {
        [IO.File]::WriteAllBytes($cleanup, $bytes)
      }
      Start-Install
      Test-That 'the next start writes them' { (Get-StoredFolder) -ceq "local_dir=''`"`$HOME`"'/../downloads/'" }
    } catch {
      $reason = "$($_.Exception.Message) $($_.ScriptStackTrace)"
      Test-That 'the sync and the move can be tested' { throw $reason }
    } finally {
      if ($withTask -and (Get-SyncTask)) { & "$env:SystemRoot\System32\schtasks.exe" /Delete /TN lftpsync /F | Out-Null }
      [IO.File]::WriteAllBytes((Get-InstallPath 'system\scripts\lftpsync-config.sh'), $configBytes)
      [IO.File]::WriteAllBytes((Get-InstallPath 'system\.core-cleanup'), $cleanupBytes)
      Remove-Item -LiteralPath (Get-InstallPath 'system\tmp\sync'), $elsewhere -Recurse -Force -ErrorAction SilentlyContinue
    }

    Write-Host ''
    Write-Host '== The ownership helper'
    $beyond = Join-Path $tempRoot "lftp4win-beyond-$runId"
    $own = @((Get-InstallPath 'keys\own-folder\file'), (Get-InstallPath 'LFTP4WIN-own.txt'), "$beyond\sub\file")
    $notOurs = Get-InstallPath 'not ours\file'
    $helperLog = Join-Path $tempRoot "lftp4win-helper-$runId.log"
    try {
      foreach ($file in $own) {
        $null = [IO.Directory]::CreateDirectory((Split-Path $file))
        [IO.File]::WriteAllText($file, 'x')
        Set-OwnPermission $file
      }
      # The system's, where this may be done. It is what a file that is not reached keeps.
      & $icacls $own[2] /setowner '*S-1-5-18' /q 2>&1 | Out-Null
      $owner = (Get-Acl -LiteralPath $own[2]).Owner
      New-Item -ItemType Junction -Path (Get-InstallPath 'keys\own-folder\beyond') -Target $beyond | Out-Null
      New-Item -ItemType Junction -Path (Get-InstallPath 'own-link') -Target $beyond | Out-Null
      Test-That 'three files have permissions of their own, and the last is the system''s, for this test' { @($own | Where-Object { Test-OwnPermission $_ }).Count -eq 3 -and $owner -match 'SYSTEM' }
      $run = Invoke-Batch -Folder (Get-InstallPath 'help') -Log $helperLog -Line '".\troubleshooting - ownership.cmd" < nul' -TimeoutSeconds 300
      ($run.Text -split '\r?\n') | Where-Object { $_ } | Select-Object -Last 4 | ForEach-Object { Write-Host "       $_" }
      Test-That 'the ownership helper resets the permissions in this folder' { -not (Test-OwnPermission $own[0]) -and -not (Test-OwnPermission $own[1]) }
      Test-That 'it changes none behind a link' { Test-OwnPermission $own[2] }
      Test-That 'and takes no file there from its owner' { (Get-Acl -LiteralPath $own[2]).Owner -eq $owner }
      # At the root of a drive, the rest of the drive is not the install's. On GitHub only, because it takes a drive letter.
      if ($env:GITHUB_ACTIONS) {
        $null = [IO.Directory]::CreateDirectory((Split-Path $notOurs))
        [IO.File]::WriteAllText($notOurs, 'x')
        # One of the install's folders, moved away with a link in its place.
        $automation = Get-InstallPath 'automation'
        $linked = Get-InstallPath 'not ours\automation'
        [IO.Directory]::Move($automation, $linked)
        New-Item -ItemType Junction -Path $automation -Target $linked | Out-Null
        [IO.File]::WriteAllText("$linked\file", 'x')
        foreach ($file in $own[0], $notOurs, "$linked\file") { Set-OwnPermission $file }
        & "$env:SystemRoot\System32\subst.exe" X: $InstallDir | Out-Null
        try {
          Test-That 'the install is at the root of a drive, for this test' { (Test-Path -LiteralPath 'X:\help') -and (Test-OwnPermission $own[0]) -and (Test-OwnPermission $notOurs) -and (Test-OwnPermission 'X:\automation\file') }
          $run = Invoke-Batch -Folder 'X:\help' -Log $helperLog -Line '".\troubleshooting - ownership.cmd" < nul' -TimeoutSeconds 300
        } finally {
          & "$env:SystemRoot\System32\subst.exe" X: /d | Out-Null
          [IO.Directory]::Delete($automation)
          [IO.Directory]::Move($linked, $automation)
        }
        Test-That 'at the root of a drive it resets the folders of the install' { -not (Test-OwnPermission $own[0]) }
        Test-That 'and no others' { Test-OwnPermission $notOurs }
        Test-That 'nor one that is a link' { Test-OwnPermission "$automation\file" }
        Remove-Item -LiteralPath "$automation\file" -Force
      }
    } catch {
      $reason = "$($_.Exception.Message) $($_.ScriptStackTrace)"
      Test-That 'the ownership helper can be tested' { throw $reason }
    } finally {
      foreach ($path in 'keys\own-folder\beyond', 'own-link') { if (Test-Path -LiteralPath (Get-InstallPath $path)) { [IO.Directory]::Delete((Get-InstallPath $path)) } }
      Remove-Item -LiteralPath $beyond, (Get-InstallPath 'keys\own-folder'), (Split-Path $notOurs), $own[1], $helperLog -Recurse -Force -ErrorAction SilentlyContinue
    }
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

  # -------------------------------------------------------------------------
  # Last, because it removes the registry value that was looked for above. On GitHub only, as the task above, because it stops programs and deletes a task.
  if ($withTask) {
    Write-Host ''
    Write-Host '== Removing what is left outside'
    $usb = Get-InstallPath 'help\remove usb.cmd'
    $fromPc = Get-InstallPath 'help\remove from this pc.cmd'
    # Its name starts the same, and nobody else has such a folder.
    $beside = "${InstallDir}-$runId"
    $own = Get-InstallPath 'system\tmp\own programs'
    $window = Join-Path $tempRoot "lftp4win-window-$runId.exe"
    $link = Join-Path $tempRoot "lftp4win-link-$runId"
    $answers = Join-Path $tempRoot "lftp4win-answers-$runId.txt"
    $helperLog = Join-Path $tempRoot "lftp4win-remove-$runId.log"
    $plainScript = Join-Path $tempRoot "lftp4win-plain-$runId.cmd"
    $valueKey = 'HKCU:\Software\Cygwin\Installations'
    $setupKey = 'HKCU:\Software\Cygwin\setup'
    $machineKey = 'HKLM:\Software\Cygwin\setup\x86_64'
    # Another user, whose registry is always loaded: the service account of Windows.
    $otherKey = 'Registry::HKEY_USERS\S-1-5-19\Software\Cygwin\Installations'
    $share = "localhost\$($InstallDir.Substring(0, 1))`$$($InstallDir.Substring(2))\system"
    $secrets = (Get-InstallPath 'home\lftpvar.txt'), (Get-InstallPath 'system\tmp\.password'), (Get-InstallPath 'system\scripts\queue\runjobs.sh')
    $programs = [ordered]@{}
    # A program that runs for some minutes, or one with a window that says whether it was asked to close.
    # Given a process and a program, the second has no window: it starts that program when the process ends.
    function Start-Own {
      param([string]$Path, [string]$Source = "$env:SystemRoot\System32\ping.exe")
      $null = [IO.Directory]::CreateDirectory((Split-Path $Path))
      if (-not (Test-Path -LiteralPath $Path)) { Copy-Item -LiteralPath $Source -Destination $Path }
      $start = New-Object Diagnostics.ProcessStartInfo $Path, $(if ($Source -eq $window) { '' } else { '-n 900 127.0.0.1' })
      $start.UseShellExecute = $false
      $start.CreateNoWindow = $true
      $start.RedirectStandardOutput = $Source -ne $window
      [Diagnostics.Process]::Start($start)
    }
    function Invoke-Helper {
      param([string]$File, [string]$Answer = '', [string]$Folder = (Get-InstallPath 'help'))
      [IO.File]::WriteAllText($answers, "$Answer`r`n")
      $run = Invoke-Batch -Folder $Folder -Log $helperLog -Line "`".\$File`" < `"$answers`"" -TimeoutSeconds 120
      Write-Host ($run.Text.Trim() -replace '(?m)^', '       ')
      $run
    }
    # The values of Cygwin that name this install.
    function Get-OwnValue {
      foreach ($hive in 'HKCU', 'HKLM') { Get-OutsideRegistryValue -Key "$hive\Software\Cygwin" | Where-Object { Test-OutsideRoot -Data $_.Data -Root $installRoots[-1], $installRoots[-2] } }
    }
    try {
      $text = [IO.File]::ReadAllText($usb)
      Test-That 'remove usb.cmd stops no program by its name alone' { $text -notmatch 'taskkill' }
      Test-That 'there is a helper that removes the task as well' { Test-Path -LiteralPath $fromPc }
      if ($text -match 'taskkill') { throw 'The helper of before is never run.' }

      New-Program -Path $window -Type WindowsApplication -Source @'
using System; using System.Diagnostics; using System.IO; using System.Windows.Forms;
public static class Program {
  [STAThread] public static void Main(string[] args) {
    if (args.Length == 2) {
      Process.GetProcessById(int.Parse(args[0])).WaitForExit();
      ProcessStartInfo start = new ProcessStartInfo(args[1], "-n 900 127.0.0.1");
      start.UseShellExecute = false; start.CreateNoWindow = true;
      File.WriteAllText(args[1] + ".id", Process.Start(start).Id.ToString());
      return;
    }
    string self = Application.ExecutablePath;
    Form form = new Form(); form.Text = "LFTP4WIN test";
    form.FormClosing += delegate(object sender, FormClosingEventArgs e) {
      File.WriteAllText(self + ".asked", "x");
    };
    Application.Run(form);
  }
}
'@
      New-Item -ItemType Junction -Path $link -Target $InstallDir | Out-Null
      # The marks of the programs that were asked to close.
      function Get-Asked { Get-ChildItem -LiteralPath $own -Filter '*.asked' -ErrorAction SilentlyContinue }
      # Everything that the folder can have left outside, and something of the install beside it.
      function Set-Traces {
        Get-Asked | Remove-Item -LiteralPath { $_.FullName }
        foreach ($file in $secrets) { $null = [IO.Directory]::CreateDirectory((Split-Path $file)); [IO.File]::WriteAllText($file, 'secret') }
        # An administrator, as on GitHub, has the values of Cygwin under HKLM and may have no such key.
        foreach ($key in $valueKey, $setupKey, $otherKey) { if (-not (Test-Path -LiteralPath $key)) { $null = New-Item -Path $key -Force } }
        New-ItemProperty -Path $valueKey -Name "lftp4win-beside-$runId" -Value "\??\$beside\system" -Force | Out-Null
        New-ItemProperty -Path $valueKey -Name "lftp4win-share-$runId" -Value "\??\UNC\$share" -Force | Out-Null
        New-ItemProperty -Path $otherKey -Name "lftp4win-user-$runId" -Value "\??\$InstallDir\system" -Force | Out-Null
        # As installs from before had it.
        New-ItemProperty -Path $setupKey -Name 'rootdir' -Value "$(Get-OutsideRealPath -Path $InstallDir)\system" -Force | Out-Null
        # A start of Cygwin writes its own value.
        Invoke-InstalledBash '-lc', 'true' | Out-Null
        if (-not (Get-SyncTask)) { & "$env:SystemRoot\System32\schtasks.exe" /Create /SC DAILY /ST 03:00 /TN lftpsync /TR 'cmd' /F | Out-Null }
        Set-SyncTaskPath -Path "`"$(Get-InstallPath 'system\scripts\lftpsync.cmd')`""
      }
      function Get-PlantedValue { param([string]$Key, [string]$Name) (Get-ItemProperty -Path $Key)."lftp4win-$Name-$runId" }
      # Whether nothing was removed yet.
      function Test-Untouched {
        @(Get-OwnValue).Count -ge 2 -and (Get-PlantedValue $valueKey 'share') -and (Get-PlantedValue $otherKey 'user') -and
        -not ($secrets | Where-Object { -not (Test-Path -LiteralPath $_) }) -and (Get-SyncTask) -and -not (Get-Asked)
      }
      $running = { param([string[]]$Name) @($Name | Where-Object { $programs[$_].HasExited }).Count -eq 0 }
      $stopped = { param([string[]]$Name) @($Name | Where-Object { -not $programs[$_].WaitForExit(2000) }).Count -eq 0 }
      function Stop-Own { param([string]$Name) $programs[$Name].Kill(); $null = $programs[$Name].WaitForExit(5000) }

      # Starts a program of the folder when another one of it was closed, and finds it again.
      function Start-Next { param([string]$After, [string]$Name) Start-Process -FilePath $window -ArgumentList $programs[$After].Id, "`"$own\$Name.exe`"" -PassThru }
      function Get-Next { param([string]$Name) Get-Process -Id ([IO.File]::ReadAllText("$own\$Name.exe.id")) -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $Name } }

      Set-Traces
      $programs['link'] = Start-Own "$link\system\tmp\own programs\link.exe"
      $programs['cygwin'] = [Diagnostics.Process]::Start((New-Object Diagnostics.ProcessStartInfo (Get-InstallPath 'system\bin\sleep.exe'), '900' -Property @{ UseShellExecute = $false; CreateNoWindow = $true }))
      $programs['polite'] = Start-Own "$own\polite.exe" -Source $window
      $programs['beside'] = Start-Own "$beside\system\bin\lftp.exe"
      $programs['user'] = Start-Own (Get-InstallPath 'downloads\own program.exe')
      Start-Sleep -Seconds 4
      Test-That 'the programs for this test run' { & $running $programs.Keys }
      Test-That 'the traces for this test are there' { (Test-Untouched) -and (Test-Path -LiteralPath "\\$share\bin") }

      # What is saved in an editor is uploaded by WinSCP, and only while that runs.
      $programs['editor'] = Start-Own "$own\notepad++.exe" -Source $window
      $programs['winscp'] = Start-Own "$own\WinSCP.exe"
      Start-Sleep -Seconds 2
      foreach ($file in 'remove usb.cmd', 'remove from this pc.cmd') {
        $run = Invoke-Helper $file -Answer 'y'
        Test-That "$file, with an editor open: names it, and closes and removes nothing" {
          $run.Exit -eq 1 -and $run.Text -match 'notepad\+\+' -and $run.Text -notmatch 'y\|n' -and (& $running $programs.Keys) -and (Test-Untouched)
        }
      }
      if (& $running 'editor') { Stop-Own 'editor' }

      foreach ($file in 'remove usb.cmd', 'remove from this pc.cmd') {
        if (-not (& $running 'winscp')) { $programs['winscp'] = Start-Own "$own\WinSCP.exe" }
        $run = Invoke-Helper $file -Answer 'n'
        Test-That "$file, with WinSCP open and answered with n: closes and removes nothing" {
          $run.Exit -eq 2 -and $run.Text -match 'y\|n' -and $run.Text -match 'upload' -and (& $running 'link', 'cygwin', 'polite', 'winscp') -and (Test-Untouched)
        }
      }
      if (& $running 'winscp') { Stop-Own 'winscp' }

      $programs['lftp'] = Start-Own "$own\lftp.exe"
      $run = Invoke-Helper 'remove usb.cmd'
      Test-That 'remove usb.cmd, with lftp running and no answer: closes and removes nothing' { $run.Exit -eq 2 -and (& $running 'link', 'cygwin', 'polite', 'lftp') -and (Test-Untouched) }

      # From here on with a file that cannot be deleted.
      Set-Traces
      foreach ($name in 'link', 'lftp') { if (-not (& $running $name)) { $programs[$name] = Start-Own "$own\$name.exe" } }
      Copy-Item -LiteralPath "$env:SystemRoot\System32\ping.exe" -Destination "$own\next.exe"
      $next = Start-Next -After 'link' -Name 'next'
      Start-Sleep -Seconds 2
      $lock = [IO.File]::Open($secrets[0], 'Open', 'Read', 'None')
      try { $run = Invoke-Helper 'remove usb.cmd' -Answer 'y' } finally { $lock.Dispose() }
      Test-That 'remove usb.cmd closes the programs of this folder' { & $stopped 'lftp', 'link', 'cygwin', 'polite' }
      Test-That 'it asks one that has a window to close by itself' { Test-Path -LiteralPath "$own\polite.exe.asked" }
      $null = $next.WaitForExit(5000)
      Test-That 'it closes a program that was started meanwhile' { (Test-Path -LiteralPath "$own\next.exe.id") -and -not (Get-Next 'next') }
      Test-That 'it leaves a program of the install beside it alone' { & $running 'beside' }
      Test-That 'and one that the user has in downloads' { & $running 'user' }
      Test-That 'no registry value names this folder, for any user' { -not @(Get-OwnValue).Count -and -not (Get-PlantedValue $otherKey 'user') }
      Test-That 'nor as a network folder' { -not (Get-PlantedValue $valueKey 'share') }
      Test-That 'the value of the install beside it is still there' { (Get-PlantedValue $valueKey 'beside') -eq "\??\$beside\system" }
      Test-That 'it deletes the files that hold a password' { -not ($secrets | Select-Object -Skip 1 | Where-Object { Test-Path -LiteralPath $_ }) }
      Test-That 'it names one that it cannot delete' { $run.Exit -eq 1 -and $run.Text -match 'lftpvar\.txt' -and $run.Text -match 'password' -and $run.Text -notmatch 'Done' }
      Test-That 'it keeps the scheduled sync' { Get-SyncTask }
      Test-That 'and leaves nothing of its own' { -not (Get-ChildItem -LiteralPath (Get-InstallPath 'system') -Filter 'lftp4win-*.tmp' -Force) }

      Set-Traces
      $programs['before'] = Start-Own "$own\before.exe"
      $next = Start-Next -After 'before' -Name 'notepad++'
      $run = Invoke-Helper 'remove usb.cmd'
      $null = $next.WaitForExit(5000)
      $programs['late editor'] = Get-Next 'notepad++'
      Test-That 'it does not force an editor that was opened meanwhile, and names it' { $programs['late editor'] -and $run.Exit -eq 1 -and $run.Text -match 'Still running: notepad\+\+' }
      if ($programs['late editor']) { Stop-Own 'late editor' }

      # As users start it: with no administrator rights. Cygwin lets the same user delete its own value under HKLM, so this is
      # one that only an administrator may change.
      Set-Traces
      $null = New-Item -Path $machineKey -Force
      New-ItemProperty -Path $machineKey -Name 'rootdir' -Value "\??\$InstallDir\system" -Force | Out-Null
      $rules = New-Object Security.AccessControl.RegistrySecurity
      $rules.SetSecurityDescriptorSddlForm('D:P(A;;KA;;;BA)(A;;KA;;;SY)(A;;KR;;;BU)')
      # Not with Set-Acl, which does not find a key that is there.
      $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($machineKey.Substring(6), [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [Security.AccessControl.RegistryRights]::ChangePermissions)
      try { $key.SetAccessControl($rules) } finally { $key.Dispose() }
      $programs['plain'] = Start-Own "$own\plain.exe"
      # Through the link, whose name has no accent: cmd reads a batch file in a code page.
      [IO.File]::WriteAllText($plainScript, "@echo off`r`ncall `"$link\help\remove usb.cmd`" < nul > `"$helperLog`" 2>&1`r`n> `"$plainScript.exit`" echo %errorlevel%`r`n")
      Remove-Item -LiteralPath $helperLog -ErrorAction SilentlyContinue
      & "$env:SystemRoot\System32\runas.exe" /trustlevel:0x20000 "$env:ComSpec /d /c $plainScript" | Out-Null
      for ($i = 0; $i -lt 60 -and -not (Test-Path -LiteralPath "$plainScript.exit"); $i++) { Start-Sleep -Seconds 1 }
      Start-Sleep -Seconds 1
      $plainSaid = if (Test-Path -LiteralPath $helperLog) { [IO.File]::ReadAllText($helperLog) }
      $plainExit = if (Test-Path -LiteralPath "$plainScript.exit") { [IO.File]::ReadAllText("$plainScript.exit").Trim() }
      Write-Host ("$plainSaid".Trim() -replace '(?m)^', '       ')
      Test-That 'remove usb.cmd, with no administrator rights: closes the programs and says what it may not remove' {
        $plainExit -eq '1' -and (& $stopped 'plain') -and $plainSaid -match 'Still in the registry: HKEY_LOCAL_MACHINE\\Software\\Cygwin\\setup\\x86_64\\rootdir' -and $plainSaid -match 'Run as administrator' -and $plainSaid -notmatch 'Done'
      }
      Test-That 'it does remove the values of this user' { @(Get-OwnValue).Count -eq 1 -and -not (Get-PlantedValue $valueKey 'share') }

      # At the root of a drive, and with nothing that could be downloading.
      Set-Traces
      $programs['root'] = Start-Own "$own\root.exe"
      Start-Sleep -Seconds 2
      & "$env:SystemRoot\System32\subst.exe" X: $InstallDir | Out-Null
      try { $run = Invoke-Helper 'remove from this pc.cmd' -Folder 'X:\help' } finally { & "$env:SystemRoot\System32\subst.exe" X: /d | Out-Null }
      Test-That 'remove from this pc.cmd, at the root of a drive: closes the program of this folder without a question' { $run.Exit -eq 0 -and $run.Text -notmatch 'y\|n' -and (& $stopped 'root') }
      Test-That 'and no other' { & $running 'beside', 'user' }
      Test-That 'it removes the registry values, the files with a password and the task' { -not @(Get-OwnValue).Count -and -not ($secrets | Where-Object { Test-Path -LiteralPath $_ }) -and -not (Get-SyncTask) }
      Test-That 'it does not say that nothing is left or running' { $run.Text -match 'Done' -and $run.Text -notmatch 'nothing' }

      # Most users never made a task.
      $run = Invoke-Helper 'remove from this pc.cmd'
      Test-That 'remove from this pc.cmd, with no task and nothing to do: is done' { $run.Exit -eq 0 -and $run.Text -match 'Done' -and $run.Text -notmatch 'task' }

      $besideSync = "$beside\system\scripts\lftpsync.cmd"
      $null = [IO.Directory]::CreateDirectory((Split-Path $besideSync))
      foreach ($there in $true, $false) {
        Set-Traces
        if ($there) { [IO.File]::WriteAllText($besideSync, '') } else { [IO.File]::Delete($besideSync) }
        Set-SyncTaskPath -Path "`"$besideSync`""
        $run = Invoke-Helper 'remove from this pc.cmd'
        if ($there) { Test-That 'remove from this pc.cmd leaves the task of another install alone' { $run.Exit -eq 0 -and (Get-SyncTask) } }
        else { Test-That 'it leaves a task whose file is gone, and says how to delete it' { $run.Exit -eq 1 -and $run.Text -match 'automation' -and (Get-SyncTask) } }
      }

      # In a terminal of this folder, the helper would close itself half way. At the end, because such a one can live on.
      Set-Traces
      $programs['last'] = Start-Own "$own\last.exe"
      Copy-Item -LiteralPath $env:ComSpec -Destination "$own\ConEmu64.exe"
      $comSpec = $env:ComSpec
      $env:ComSpec = "$own\ConEmu64.exe"
      try { $run = Invoke-Helper 'remove usb.cmd' } finally { $env:ComSpec = $comSpec }
      Test-That 'remove usb.cmd, in a terminal of this folder: says so, and closes and removes nothing' { $run.Exit -eq 1 -and $run.Text -match 'Explorer' -and (& $running 'last') -and (Test-Untouched) }
    } catch {
      $reason = "$($_.Exception.Message) $($_.ScriptStackTrace)"
      Test-That 'the removal can be tested' { throw $reason }
    } finally {
      foreach ($process in $programs.Values) { if ($process -and -not $process.HasExited) { $process.Kill(); $null = $process.WaitForExit(5000) } }
      if (Get-SyncTask) { & "$env:SystemRoot\System32\schtasks.exe" /Delete /TN lftpsync /F | Out-Null }
      foreach ($key in $valueKey, $otherKey) { if (Test-Path -LiteralPath $key) { Remove-ItemProperty -Path $key -Name "lftp4win-*-$runId" -ErrorAction SilentlyContinue } }
      if (Test-Path -LiteralPath $link) { [IO.Directory]::Delete($link) }
      Remove-Item -LiteralPath $beside, $own, $window, "$window.cs", $answers, $helperLog, $plainScript, "$plainScript.exit", (Get-InstallPath 'downloads\own program.exe') -Recurse -Force -ErrorAction SilentlyContinue
    }
  }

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
