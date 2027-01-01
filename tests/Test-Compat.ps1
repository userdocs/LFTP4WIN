#Requires -Version 5.1
<#
.SYNOPSIS
  Checks that an install people already have survives an update to the
  LFTP4WIN-CORE skeleton on disk.

.DESCRIPTION
  Makes an install with the installer and the skeleton that were on master
  before the work on the modernise branch, and updates it with its own updater.
  An install in use keeps the launcher, the updater and the portable-init.sh it
  was made with, so a new skeleton has to work with those.

  The stages are: install, start, update, start both ways, rename the folder,
  update again, start. The second update matters: an update leaves alone what
  the exclude list already on disk names, so a fault in a new list first shows
  one update later. Last, the installer in this repository runs over a second old
  install, which is how its users get a new launcher and updater.

  The scripts of an old install report success whatever happened. That is why
  the checks look at what is there afterwards, and not only at exit codes.

  The Cygwin packages are today's, because Cygwin's setup installs no others.
  It needs git on PATH and internet access.

.PARAMETER CorePath
  The LFTP4WIN-CORE checkout to update to. Tracked files are taken as they are
  on disk, committed or not. A new file is only included once it has been added
  with "git add".

.PARAMETER InstallDir
  An empty or missing folder to install into, without spaces in the path. The
  test renames it to the same name with "-moved-" and an accented e at the end. Defaults to a new
  temp folder.

.PARAMETER Keep
  Keep the install and the logs when every check passes. They are always kept
  when a check fails.

.PARAMETER LockTimeoutMinutes
  Only one install test runs on a machine at a time. If another is running,
  wait this long for it to finish, then exit with code 3. Use 0 to not wait.

.EXAMPLE
  .\tests\Test-Compat.ps1 -CorePath ..\LFTP4WIN-CORE
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$CorePath,
  [string]$InstallDir,
  [switch]$Keep,
  [int]$LockTimeoutMinutes = 60
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Common.ps1') -TestTitle 'Older install test'
. (Join-Path $PSScriptRoot 'Outside.ps1')

# The commits that were on master on 2026-12-31. They stay as they are when
# master moves on, or this would no longer be an old install.
$oldInstaller = 'acb97f07033fc08a404cd58c283f54fd322e9421'
$oldInstallerHash = '735C9F077DD9A0373034EE520573BE0E52D19F02551519AF8471613C12754124'
$oldCore = '6138e2892d77f59042fbf4812b3f3425644d50bc'
# Where the old installer and its portable-init.sh get the skeleton.
$coreUrl = 'https://github.com/userdocs/LFTP4WIN-CORE/archive/master.zip'

# What an update must leave as the user has it. This is written out, and not
# read from the exclude list, so that a name missing from the list is noticed.
$userFiles = @(
  'home\.bashrc'
  'home\.ssh\config'
  'system\applications\conemu\ConEmu.xml'
  'system\applications\kitty\kitty.ini'
  'system\applications\kitty\Sessions\Default%20Settings'
  'system\applications\notepad\config.xml'
  'system\applications\VSCode\data\user-data\User\settings.json'
  'system\applications\winscp\WinSCP.ini'
  'system\etc\lftp.conf'
  'system\etc\notifications'
  'system\scripts\lftp-conf-override.sh'
  'system\scripts\lftpsync-config.sh'
  'system\scripts\queue\jobs.sh'
)

# These too, but only since the exclude list names them. An update obeys the list
# that is there before it, so the first one still replaces them.
$laterUserFiles = @(
  'system\applications\notepad\contextMenu.xml'
  'system\applications\notepad\shortcuts.xml'
  'system\applications\notepad\toolbarIcons.xml'
)

# In the skeleton, but not in an install. .core-cleanup removes them.
$notInstalled = '^(\.gitattributes|LICENSE\.txt|README\.md|docs/.*|system/scripts/install\.iperf\.sh)$'

$lock = Enter-InstallTestLock -TimeoutMinutes $LockTimeoutMinutes

# Set before anything can fail, because the clean-up at the end reads them.
$outsideBefore = $null
$installRoots = @()
$work = $null
$finished = $false
$firstDir = $null
$savedChere = $env:CHERE_INVOKING

try {
  if ($InstallDir) { $InstallDir = New-InstallFolder -Path $InstallDir }
  $tempRoot = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }
  $runId = [Guid]::NewGuid().ToString('N').Substring(0, 8)
  $work = New-InstallFolder -Path (Join-Path $tempRoot "lftp4win-compat-$runId")
  if (-not $InstallDir) { $InstallDir = New-InstallFolder -Path (Join-Path $work 'LFTP4WIN') }
  # With an accent, as in the name of many a Windows user.
  $moved = "-moved-$([char]0xE9)"
  $movedDir = "$InstallDir$moved"
  # An earlier run can leave it, and the install would be moved into it.
  if (Test-Path -LiteralPath $movedDir) { throw "There is a folder already where the test would move the install: $movedDir" }

  # The old installer writes its folder to the registry, and cygwin1.dll writes
  # it once for each place the folder has been.
  $installRoots = @($InstallDir, (Get-OutsideRealPath -Path $InstallDir) | ForEach-Object { "$_\system"; "$_$moved\system" })
  $overDir = New-InstallFolder -Path (Join-Path $work 'over')
  $installRoots += @($overDir, (Get-OutsideRealPath -Path $overDir) | ForEach-Object { "$_\system" })
  $outsideBefore = Get-OutsideRegistryState -Key 'HKCU\Software\Cygwin', 'HKLM\SOFTWARE\Cygwin'

  # With this set, a login shell stays in the caller's folder, and
  # portable-init.sh then deletes ../docs and ../README.md there.
  $env:CHERE_INVOKING = $null

  # -------------------------------------------------------------------------
  # Helpers
  # -------------------------------------------------------------------------
  # The lines that say something went wrong. bash always prints the first two
  # when it has no terminal.
  function Get-ErrorLine {
    param([string]$Text)
    @($Text -split '\r?\n' | Where-Object {
      $_ -notmatch 'cannot set terminal process group|no job control in this shell' -and
      $_ -match 'command not found|No such file|syntax error|permission denied|invalid fstab|cannot |not recognized|: line \d+:|^bsdtar: |^curl: '
    })
  }

  # Starts the install with one of its own launchers. The line that would open a
  # window runs the probe instead, in the environment the launcher made. bash has
  # no path in front, as in the WinSCP commands, so that a wrong PATH shows.
  function Test-Start {
    param([string]$When, [string]$Launcher, [string]$WindowLine, [string]$User = [Environment]::UserName, [switch]$GroupFile, [switch]$OldMounts)
    Write-Host ''
    Write-Host "== Start $When, with $Launcher"
    $copy = 'compat-start.cmd'
    try {
      Copy-Replaced -Source "$InstallDir\$Launcher" -Destination "$InstallDir\$copy" -Old $WindowLine -New "bash -li `"$probe`""
    } catch {
      $reason = $_.Exception.Message
      Test-That "${When}: the launcher is as this test knows it" { throw $reason }
      return
    }
    $run = Invoke-Batch -Folder $InstallDir -Log "$work\start-$($When.Replace(' ', '-')).log" -Line ".\$copy < nul" -TimeoutSeconds 120
    $found = @{}
    foreach ($match in [regex]::Matches($run.Text, '(?m)^probe-(\w+)=(.*?)\r?$')) { $found[$match.Groups[1].Value] = $match.Groups[2].Value }
    $errors = @(Get-ErrorLine -Text $run.Text)
    $errors | ForEach-Object { Write-Host "       $_" }
    $homeDir = "$(Get-OutsideRealPath -Path $InstallDir)\home"

    Test-That "${When}: ends by itself with exit code 0" { $run.Exit -eq 0 }
    Test-That "${When}: gets as far as the shell" { $found['end'] -eq 'yes' }
    Test-That "${When}: HOME is the folder's home" { (Get-OutsideRealPath -Path $found['home']) -eq $homeDir }
    # ssh and others ask for this one and not for HOME.
    Test-That "${When}: the account's home is the folder's home" { (Get-OutsideRealPath -Path $found['account']) -eq $homeDir }
    Test-That "${When}: the user inside is $User" { $found['user'] -eq $User }
    # The old scripts write a group file at every start. It counts only as long as the old skeleton is there.
    Test-That "${When}: the group file is $(if ($GroupFile) { 'read' } else { 'not read' })" { $found['group'] -eq $(if ($GroupFile) { 'read' } else { 'unread' }) }
    # The old launcher writes its own mount table at every start, and the new skeleton puts it right before the shell opens.
    Test-That "${When}: Cygwin leaves the permissions to $(if ($OldMounts) { 'itself' } else { 'Windows' })" { $found['noacl'] -eq $(if ($OldMounts) { '0' } else { '3' }) }
    if (-not $OldMounts) {
      Test-That "${When}: fstab is the one in tests/golden" {
        (Get-FileHash -LiteralPath "$InstallDir\system\etc\fstab").Hash -eq (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot 'golden\fstab')).Hash
      }
    }
    Test-That "${When}: ssh reads the user's own settings" { $found['ssh'] -eq 'hostname compat.invalid' }
    Test-That "${When}: lftp runs" { $found['lftp'] -like 'LFTP*' }
    Test-That "${When}: the shell has the functions the WinSCP commands use" { $found['functions'] -eq 'function function' }
    Test-That "${When}: ssh-pageant is there" { $found['agent'] -eq 'yes' }
    Test-That "${When}: nothing went wrong on the way" { -not $errors.Count }
  }

  function Test-FromTerminal {
    param([string]$When, [hashtable]$More = @{})
    Test-Start -When $When @More -Launcher 'LFTP4WIN-terminal.cmd' -WindowLine 'start "" "%LFTP4WIN_ROOT%\bin\mintty.exe" --nopin --title LFTP4WIN -e /bin/bash -li'
  }

  function Get-UserFileHash {
    $hashes = @{}
    foreach ($file in $userFiles) {
      $path = Join-Path $InstallDir $file
      $hashes[$file] = if (Test-Path -LiteralPath $path) { (Get-FileHash -LiteralPath $path).Hash } else { 'missing' }
    }
    $hashes
  }

  # Updates the install with its own updater. The answers are: do not update
  # Cygwin, do not skip the skeleton.
  function Test-Update {
    param([string]$When, [hashtable]$UserHashes)
    Write-Host ''
    Write-Host "== The $When"
    $marker = "$InstallDir\system\$markerName"
    if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $marker -Force }
    $started = Get-Date
    $run = Invoke-Batch -Folder $InstallDir -Log "$work\$($When.Replace(' ', '-')).log" -Line ".\LFTP4WIN-updater.cmd < `"$answers`"" -TimeoutSeconds 300
    $errors = @(Get-ErrorLine -Text $run.Text)
    $errors | ForEach-Object { Write-Host "       $_" }
    Test-That "${When}: the updater ends with exit code 0" { $run.Exit -eq 0 -and $run.Text -match 'update completed successfully' }
    Test-That "${When}: the new skeleton was unpacked" { [IO.File]::ReadAllText($marker).Trim() -eq $runId }
    Test-That "${When}: nothing went wrong on the way" { -not $errors.Count }
    $now = Get-UserFileHash
    foreach ($file in $userFiles) { Test-That "${When}: keeps the user's $file" { $now[$file] -eq $UserHashes[$file] } }
    $differences = @(Get-SkeletonDifference -Zip $newZip -Since $started)
    $differences | Select-Object -First 20 | ForEach-Object { Write-Host "       $_" }
    Test-That "${When}: every file of the skeleton arrived" { -not $differences.Count }
  }

  # The files of the zip that the install does not have, or has differently, or
  # has from before. An update gives every file it writes the time of that moment.
  # A new exclude list that names too much shows only by the time, because the
  # files are there from the update before.
  function Get-SkeletonDifference {
    param([string]$Zip, [datetime]$Since)
    # Not every file system keeps a time to the second.
    $Since = $Since.AddSeconds(-2)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $sha = [Security.Cryptography.SHA256]::Create()
    $archive = [IO.Compression.ZipFile]::OpenRead($Zip)
    try {
      foreach ($entry in $archive.Entries) {
        $name = $entry.FullName.Substring($entry.FullName.IndexOf('/') + 1)
        $path = $name.Replace('/', '\')
        # A folder has no name. home is the user's, and an update never writes there.
        if (-not $entry.Name -or $name -match $notInstalled -or $name -like 'home/*' -or $userFiles -contains $path) { continue }
        $path = Join-Path $InstallDir $path
        if (-not (Test-Path -LiteralPath $path)) { "$name is missing"; continue }
        $stream = $entry.Open()
        try { $hash = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') } finally { $stream.Dispose() }
        if ((Get-FileHash -LiteralPath $path).Hash -ne $hash) { "$name is not the new one"; continue }
        if ((Get-Item -LiteralPath $path -Force).LastWriteTime -lt $Since) { "$name was left as it was" }
      }
    } finally {
      $archive.Dispose()
      $sha.Dispose()
    }
  }

  # -------------------------------------------------------------------------
  # The old installer, the new skeleton and the probe
  # -------------------------------------------------------------------------
  $newZip = Join-Path $work 'new-core.zip'
  $markerName = '.compat-marker'
  [IO.File]::WriteAllText("$work\$markerName", $runId)
  New-CoreArchive -CorePath $CorePath -Destination $newZip -Marker "$work\$markerName"

  $download = Join-Path $work 'old-installer.cmd'
  Invoke-WebRequest -Uri "https://raw.githubusercontent.com/userdocs/LFTP4WIN/$oldInstaller/LFTP4WIN-installer.cmd" -OutFile $download -UseBasicParsing
  if ((Get-FileHash -LiteralPath $download).Hash -ne $oldInstallerHash) { throw 'The old installer is not the one that was expected.' }
  # The first of the two is where the installer itself gets the skeleton.
  Copy-Replaced -Source $download -Destination "$InstallDir\LFTP4WIN-installer.cmd" -Old $coreUrl -New $coreUrl.Replace('master.zip', "$oldCore.zip") -Expected 2

  $answers = Join-Path $work 'answers.txt'
  [IO.File]::WriteAllText($answers, "n`r`nn`r`n")

  $probe = Join-Path $work 'probe.sh'
  [IO.File]::WriteAllText($probe, @'
echo "probe-home=$(cygpath -w "$HOME")"
echo "probe-user=$(id -un)"
echo "probe-account=$(cygpath -w "$(getent passwd "$(id -un)" | cut -d: -f6)")"
echo 'compat-group:S-1-5-32-9999:4242:' >> /etc/group
echo "probe-group=$(getent group compat-group > /dev/null && echo read || echo unread)"
echo "probe-ssh=$(ssh -G compat-host | grep '^hostname ')"
echo "probe-noacl=$(mount | grep -cE ' on (/|/usr/bin|/usr/lib) type [^ ]+ \(binary,noacl')"
echo "probe-lftp=$(lftp --version | head -n 1)"
echo "probe-functions=$(echo $(type -t winscp_to_bash lftp_conf_override))"
echo "probe-agent=$([[ -S "$SSH_AUTH_SOCK" ]] && echo yes || echo no)"
echo "probe-end=yes"
'@.Replace("`r`n", "`n"))

  Write-Host "Old installer: $oldInstaller"
  Write-Host "Old skeleton : $oldCore"
  Write-Host "New skeleton : $CorePath"
  Write-Host "Install to   : $InstallDir"

  # -------------------------------------------------------------------------
  # The stages
  # -------------------------------------------------------------------------
  Write-Host ''
  Write-Host '== Old install'
  # With no input, the pause of a minute at its end is over at once. Its exit
  # code is that of the pause, so its last message counts instead.
  $install = Invoke-Batch -Folder $InstallDir -Log "$work\install.log" -Line '.\LFTP4WIN-installer.cmd < nul' -TimeoutSeconds 1200
  $made = $install.Text -match 'Installing \[LFTP4WIN Portable\] succeeded'
  Test-That 'the old installer succeeds' { $made }

  if ($made) {
    # The one line in the start script that names the skeleton, to the new one.
    $init = "$InstallDir\system\portable-init.sh"
    $zipUrl = 'file:///cygdrive/' + $newZip.Substring(0, 1).ToLowerInvariant() + $newZip.Substring(2).Replace('\', '/')
    Copy-Replaced -Source $init -Destination $init -Old $coreUrl -New $zipUrl

    # Something of the user's own in every file that is theirs.
    New-Item -ItemType Directory -Path "$InstallDir\home\.ssh" -Force | Out-Null
    [IO.File]::WriteAllText("$InstallDir\home\.ssh\config", "Host compat-host`n  HostName compat.invalid`n")
    foreach ($file in $userFiles) { [IO.File]::AppendAllText((Join-Path $InstallDir $file), "`n# the user's own line`n") }

    # The old skeleton leaves the user to the passwd file that the old scripts write.
    Test-FromTerminal -When 'before the update' -More @{ User = 'LFTP4WIN'; GroupFile = $true; OldMounts = $true }
    $userHashes = Get-UserFileHash

    Test-Update -When 'first update' -UserHashes $userHashes

    # The old updater reads one line of this and gives it to Cygwin's setup.
    Test-That 'first update: the package list is one line the old updater can read' {
      $lines = @([IO.File]::ReadAllText("$InstallDir\system\.core-update-requirements").Trim() -split '\r?\n')
      $lines.Count -eq 1 -and $lines[0] -match '^[\w.+-]+(,[\w.+-]+)+$' -and ($lines[0] -split ',') -contains 'lftp'
    }

    Test-FromTerminal -When 'after the update'
    Test-NoOwnPermission -When 'after the update' -InstallDir $InstallDir
    Test-That 'after the update: the helper for the recycle bin is gone' { -not (Test-Path -LiteralPath "$InstallDir\help\troubleshooting - ownership - recycle bin.cmd") }
    Test-Start -When 'after the update, by double click' -Launcher 'Double Click Me - WinSCP Startup.cmd' -WindowLine 'start "" "%LFTP4WIN_ROOT%\applications\winscp\WinSCP.exe"'

    foreach ($file in $laterUserFiles) { [IO.File]::AppendAllText((Join-Path $InstallDir $file), "`n<!-- the user's own line -->`n") }
    $userFiles += $laterUserFiles
    $userHashes = Get-UserFileHash

    Move-Item -LiteralPath $InstallDir -Destination $movedDir
    $InstallDir = $movedDir
    # The updater goes first, because it is the one that writes no mount table.
    Test-Update -When 'second update, in a renamed folder' -UserHashes $userHashes
    Test-FromTerminal -When 'after the second update'
    Test-NoOwnPermission -When 'after the second update' -InstallDir $InstallDir

    Write-Host ''
    Write-Host '== The new installer over an old install'
    $firstDir = $InstallDir
    $InstallDir = $overDir
    Copy-Replaced -Source $download -Destination "$InstallDir\LFTP4WIN-installer.cmd" -Old $coreUrl -New $coreUrl.Replace('master.zip', "$oldCore.zip") -Expected 2
    $install = Invoke-Batch -Folder $InstallDir -Log "$work\over-old.log" -Line '.\LFTP4WIN-installer.cmd < nul' -TimeoutSeconds 1200
    Test-That 'over an old install: the old installer succeeds' { $install.Text -match 'Installing \[LFTP4WIN Portable\] succeeded' }
    New-Item -ItemType Directory -Path "$InstallDir\home\.ssh" -Force | Out-Null
    [IO.File]::WriteAllText("$InstallDir\home\.ssh\config", "Host compat-host`n  HostName compat.invalid`n")
    Test-FromTerminal -When 'before the new installer' -More @{ User = 'LFTP4WIN'; GroupFile = $true; OldMounts = $true }

    Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\LFTP4WIN-installer.cmd') -Destination "$InstallDir\LFTP4WIN-installer.cmd" -Force
    $saved = $env:LFTP4WIN_UNATTENDED, $env:LFTP4WIN_CORE_URL
    try {
      $env:LFTP4WIN_UNATTENDED = '1'
      $env:LFTP4WIN_CORE_URL = ([Uri]$newZip).AbsoluteUri
      $install = Invoke-Batch -Folder $InstallDir -Log "$work\over-new.log" -Line '.\LFTP4WIN-installer.cmd < nul' -TimeoutSeconds 1200
    } finally {
      $env:LFTP4WIN_UNATTENDED, $env:LFTP4WIN_CORE_URL = $saved
    }
    $made = $install.Exit -eq 0 -and $install.Text -match 'Installing \[LFTP4WIN Portable\] succeeded'
    if (-not $made) { ($install.Text -split '\r?\n') | Select-Object -Last 15 | ForEach-Object { Write-Host "       $_" } }
    Test-That 'over an old install: the new installer succeeds' { $made }
    foreach ($file in 'LFTP4WIN-updater.cmd', 'LFTP4WIN-terminal.cmd', 'system\portable-init.sh') {
      Test-That "over an old install: $file is the new one" {
        (Get-FileHash -LiteralPath "$InstallDir\$file").Hash -eq (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot "golden\$(Split-Path $file -Leaf)")).Hash
      }
    }
    Test-FromTerminal -When 'after the new installer'
    Test-NoOwnPermission -When 'after the new installer' -InstallDir $InstallDir
  } else {
    ($install.Text -split '\r?\n') | Select-Object -Last 15 | ForEach-Object { Write-Host "       $_" }
  }

  $failed = Complete-Checks
  $finished = -not $failed
  if ($failed) {
    Write-Host "Install : $InstallDir"
    Write-Host "Logs    : $work"
    exit 1
  }
  exit 0
} finally {
  try {
    if ($null -ne $savedChere) { $env:CHERE_INVOKING = $savedChere }
    # Only programs that run from the install, such as one a time limit left over.
    foreach ($process in Get-Process) {
      if ($process.Path -and ($InstallDir, $firstDir | Where-Object { $_ -and $process.Path.StartsWith("$_\", 'OrdinalIgnoreCase') })) {
        Write-Host "Stopping $($process.Name), which was left running."
        Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
      }
    }
    if ($finished -and -not $Keep) {
      foreach ($folder in $InstallDir, $firstDir, $work) {
        if (-not $folder) { continue }
        try {
          if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -Force }
        } catch {
          Write-Warning "Could not remove ${folder}: $($_.Exception.Message)"
        }
      }
    }
    Restore-OutsideRegistry -Before $outsideBefore -InstallRoot $installRoots | ForEach-Object { Write-Host "Registry: $_" }
  } finally {
    $lock.Dispose()
  }
}
