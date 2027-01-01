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

if "%TERMINAL%" == "conemu" (
  start "" "%LFTP4WIN_ROOT%\applications\conemu\ConEmu64.exe" -cmd {Bash::bash}
)

if "%TERMINAL%" == "mintty" (
  start "" "%LFTP4WIN_ROOT%\bin\mintty.exe" --nopin --title LFTP4WIN -e /bin/bash -li
)

if "%TERMINAL%" == "wt" (
  start "" wt -w 0 nt --title LFTP4WIN "%LFTP4WIN_ROOT%\bin\bash.exe" -li
)
