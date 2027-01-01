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
  spaces in its name.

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

try {
  # With a space and an accent, as in the name of many a Windows user.
  if (-not $InstallDir) { $InstallDir = Join-Path $tempRoot "lftp4win t$([char]0xE9)st $runId" }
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

  $savedCoreUrl = $env:LFTP4WIN_CORE_URL
  $savedUnattended = $env:LFTP4WIN_UNATTENDED
  $env:LFTP4WIN_UNATTENDED = '1'
  if ($CoreUrl) { $env:LFTP4WIN_CORE_URL = $CoreUrl }

  Push-Location -LiteralPath $InstallDir
  try {
    # ".\" because cmd does not look in the current folder for a bare name when
    # NoDefaultCurrentDirectoryInExePath is set.
    & $env:ComSpec /d /c '.\LFTP4WIN-installer.cmd'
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
    $names = 'LFTP4WIN_BASE', 'LFTP4WIN_ROOT', 'PATH', 'HOME', 'GROUP', 'GRP', 'SHELL', 'CHERE_INVOKING'
    $saved = @{}
    foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
    try {
      $env:LFTP4WIN_BASE = "$InstallDir\"
      $env:LFTP4WIN_ROOT = "$InstallDir\system"
      $env:PATH = "$InstallDir\system\bin"
      $env:HOME = "$InstallDir\home"
      $env:GROUP = 'None'
      $env:GRP = $null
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
  Test-That 'fstab mounts /cygdrive' {
    (Get-Content -LiteralPath (Get-InstallPath 'system\etc\fstab') -Raw) -match 'none /cygdrive cygdrive'
  }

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

    # TRIAL for item 5, to be taken out again: a mount table that names no folder.
    Write-Host ''
    Write-Host '== Trial'
    try {
      $trialTable = "/ / ntfs override,bind,binary,noacl 0 0`n/bin /usr/bin ntfs override,bind,binary,noacl 0 0`n/lib /usr/lib ntfs override,bind,binary,noacl 0 0`nnone /cygdrive cygdrive binary,noacl,posix=0,sparse,user 0 0`n"
      $fstab = Get-InstallPath 'system\etc\fstab'
      $fstabBytes = [IO.File]::ReadAllBytes($fstab)
      [IO.File]::WriteAllText((Get-InstallPath 'system\tmp\trial.sh'), @'
mount
echo "root=$(cygpath -m /) bin=$(cygpath -m /usr/bin) lib=$(cygpath -m /usr/lib)"
echo "back: $(cygpath -u "$(cygpath -w /bin)") $(cygpath -u "$(cygpath -w /)")"
rm -rf /tmp/trial-new /tmp/trial-link /tmp/trial-run /usr/bin/trial-new
echo x > /tmp/trial-new; echo x > /usr/bin/trial-new; ln -s trial-new /tmp/trial-link; cat /tmp/trial-link
printf '#!/bin/bash\necho script runs\n' > /tmp/trial-run; /tmp/trial-run
lftp --version | head -n 1; ssh -V; curl --version | head -n 1; perl -v 2>&1 | sed -n 2p
eval "$(ssh-pageant -ra /tmp/trial-agent)"; ls -l /tmp/trial-agent; ssh-add -l; kill "$SSH_PAGEANT_PID"
grep -l fstab /etc/postinstall/* /etc/postinstall/.* /etc/preremove/* 2> /dev/null
for p in /proc/[0-9]*; do echo "running: $(cat $p/exename)"; done
'@.Replace("`r`n", "`n"))
      $env:CYGWIN = 'winsymlinks:sys'
      foreach ($case in 'the table as it is today', 'the table with no folder in it', 'the same, with the folder renamed') {
        Write-Host "-- $case"
        if ($case -like '*no folder*') { [IO.File]::WriteAllText($fstab, $trialTable) }
        $kept = $InstallDir
        if ($case -like '*renamed*') { $InstallDir = "$kept 2 $([char]0xFC)"; Rename-Item -LiteralPath $kept -NewName (Split-Path $InstallDir -Leaf) }
        try {
          Invoke-InstalledBash '-l', '/tmp/trial.sh' 2>&1 | ForEach-Object { Write-Host "       $_" }
          foreach ($file in 'system\tmp\trial-new', 'system\bin\trial-new', 'system\tmp\trial-link') {
            $item = Get-Item -LiteralPath (Get-InstallPath $file) -Force
            $own = @((Get-Acl -LiteralPath $item.FullName).Access | Where-Object { -not $_.IsInherited }).Count
            Write-Host "       ${file}: $($item.Attributes), $own permissions of its own"
          }
        } finally {
          if ($InstallDir -ne $kept) { Rename-Item -LiteralPath $InstallDir -NewName (Split-Path $kept -Leaf); $InstallDir = $kept }
        }
      }
    } catch {
      Write-Host "       TRIAL STOPPED: $($_.Exception.Message)"
    } finally {
      Remove-Item -LiteralPath Env:CYGWIN -ErrorAction SilentlyContinue
      [IO.File]::WriteAllBytes($fstab, $fstabBytes)
      foreach ($file in 'tmp\trial.sh', 'tmp\trial-new', 'tmp\trial-link', 'tmp\trial-run', 'bin\trial-new') { Remove-Item -LiteralPath (Get-InstallPath "system\$file") -Force -ErrorAction SilentlyContinue }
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
    $update = Invoke-Batch -Folder $InstallDir -Log $updateLog -Line ".\LFTP4WIN-updater.cmd < `"$answers`"" -TimeoutSeconds 900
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
  $outsideChanges = @(Compare-OutsideState -Before $outsideBefore -After $outsideAfter -AllowedInstallRoot $installRoots)
  foreach ($change in $outsideChanges) { Test-That "outside: $change" { $false } }
  if (-not $outsideChanges.Count) { Test-That 'outside: nothing changed' { $true } }

  $failed = Complete-Checks

  if ($coreZip) { Remove-Item -LiteralPath $coreZip -Force -ErrorAction SilentlyContinue }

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
