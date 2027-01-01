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

# POWERSHELL PART
$ErrorActionPreference = 'Stop'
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
if ($env:LFTP4WIN_RESET) { exit [int](-not (Reset-Permission -Root $env:LFTP4WIN_RESET)) }
$setup = [IO.File]::OpenRead($env:LFTP4WIN_SETUP)
$good = Test-CygwinSignature -File $setup -Signature ([IO.File]::ReadAllBytes("${env:LFTP4WIN_SETUP}.sig"))
$setup.Dispose()
# 1 is any other error
exit $(if ($good) { 0 } else { 2 })
