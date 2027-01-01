# LFTP4WIN Installer

This is a deployment tool that allows you to install a portable and configured Cygwin x64 installation to use with the [LFTP4WIN-CORE](https://github.com/userdocs/LFTP4WIN-CORE) solution.

The script is configured to install the required components automatically and you don't need to edit anything to get this to work out of the box. Just follow the installation instructions.

If you require a specific setting to be modified, configuration options are set in the `LFTP4WIN-installer.cmd` using a text editor.

## Configuration

There are some configuration options that you can change in the `LFTP4WIN-installer.cmd`. These are the only only options that should be modified.

```bat
:: Show the packet manager if you need to specify a program version during installation instead of using the current release (default), like openssh 7.9 instead of 8.0 for Lftp.
set CYGWIN_PACKET_MANAGER=

:: Select the packages to be installed automatically - required packages for LFTP4WIN:bsdtar,bash-completion,curl,lftp,ssh-pageant,openssh
set CYGWIN_PACKAGES=wget,ca-certificates,gnupg,bsdtar,bash-completion,curl,lftp,ssh-pageant,openssh,openssl,sshpass,procps-ng

:: Install the LFTP4WIN Skeleton files to use lftp via WinSCP and Conemu. Installs Conemu, kitty, WinSCP, notepad++ and makes a few minor modifications to the default cygin installation.
set INSTALL_LFTP4WIN_CORE=yes

:: change the URL to the closest mirror https://cygwin.com/mirrors.html
set CYGWIN_MIRROR=https://www.mirrorservice.org/sites/sourceware.org/pub/cygwin/
```

The settings are the lines that start with `set`, between `CONFIG CUSTOMIZATION START` and `CONFIG CUSTOMIZATION END`. Everything below them is the installer itself.

## Installation

Download and extract the `LFTP4WIN-installer.cmd` to a folder where you want to install LFTP4WIN.

_The folder can have spaces, brackets and accents in its name. Avoid `!`, `%`, `&`, `^` and `#`._

Double click it to start. You need a 64-bit Windows and no administrator rights. The installer runs in the Windows PowerShell that is part of Windows, or in PowerShell 7 where Windows no longer has that one.

Once Cygwin has been installed `LFTP4WIN-CORE` will be downloaded and applied to the Cygwin installation.

When the installer is finished it will look like this.

![packages](https://github.com/userdocs/LFTP4WIN-CORE/raw/master/docs/assets/img-docs/install-complete.jpg)

Note: If the install was not complete because your firewall blocks parts of the setup you can simply run the installer over to download the required files.

### What is checked

- Everything is downloaded over HTTPS with TLS 1.2 or newer. A server with a wrong certificate, an error page or a redirect to plain HTTP stops the install.
- Cygwin's setup program is run only when it is signed with [Cygwin's own key](https://cygwin.com/key/pubring.asc). The updater checks this too. Cygwin's setup then checks every package it installs.
- The `LFTP4WIN-CORE` zip must be complete, and nothing in it may land outside the folder you install to.

If Cygwin ever changes its key, the installer and the updater stop and say so. Get the newest installer from here and run it again.

Update Cygwin with `LFTP4WIN-updater.cmd`, and not by starting Cygwin's setup program yourself: without the right options it does not know which folder is meant.

An updater from before this version does not check Cygwin's setup program. To get the new one, run the new installer in the same folder. That resets the files that came with `LFTP4WIN-CORE`, so keep a copy of what you changed in them.

## Post Installation
`cmd` files what they do:

`Double Click Me - WinSCP Startup.cmd` - Starts WinSCP and `kageant` if key files are present.

`LFTP4WIN-import.cmd` - Imports your settings from another installation (2.0 or greater) by running this script and selecting the previous LFTP4WIN installation.

`LFTP4WIN-installer.cmd` - The main installation script. Installing this again will reset everything.

`LFTP4WIN-terminal.cmd` - Starts a local terminal session in the home folder and loads your key files via  `kageant` if keys files are present.

`LFTP4WIN-updater.cmd` - Updates Cygwin and `LFTP4WIN-CORE` with no settings lost.

## Using LFTP4WIN

_Please use this [readme](https://github.com/userdocs/LFTP4WIN-CORE/blob/master/README.md) to understand how to properly use this solution._

Run the `Double Click Me - WinSCP Startup.cmd` to initialize the setup and start WinSCP.

All major features are handled by custom commands you can use once connected after configuring a session.

## Cygwin

Run the `LFTP4WIN-terminal.cmd` to access Cygwin bash via the ConEmu terminal.

The installation installs `apt-cyg` a Cygwin `apt` style packet manager. Read more here.

<https://github.com/kou1okada/apt-cyg>

## Updating

You can updated the installation using this script - `LFTP4WIN-updater.cmd`

It will present you two yes or no options.

`Update Cygwin? [y|n]:` - `y` or `n`

`y` - This will start the Cygwin update process which leads to the second question.

`n` - Will skip the Cygwin update and just skip to the `LFTP4WIN-CORE` update.

`Open Cygwin packet manager? [y|n]:` - `y` or `n`

`y` - This will open the Cygwin packet manger and allow you to add or remove packages.

`n` - This will run the updater with no interaction. It will update installed and base components of the Cygwin installation.

`LFTP4WIN-CORE` is always updated by pulling the repo from GitHub and unpacking over your existing installation.

## Moving the folder

You can rename the folder or move it somewhere else. Finish queued downloads first, and close the programs that run from it.

Then start LFTP4WIN once from its new place, with `Double Click Me - WinSCP Startup.cmd` or `LFTP4WIN-terminal.cmd`. That start puts right what still names the old place. This includes the scheduled `lftpsync` task and the folder it downloads to, when that is in the LFTP4WIN folder. A sync that is due before that start does not run.

The task is left alone when LFTP4WIN is still in the old place too, as with a copy, or when the drive it was on is not there. Use the WinSCP command `lftpsync setup` if the sync should run from the new place then. Use it too when a start says that it could not change the task.

A move from a folder that an older version was last started in is not noticed. Update first, start it once, and then move it.

An updater made by an older version stops in a folder with a `)` in its name. Give the folder a name without one for the update, and its own name back afterwards. Do not run the installer there for this: it resets your settings.

## Testing

`tests/Test-Install.ps1` does a real install into an empty temp folder, updates it and checks the result. `tests/Test-Compat.ps1` makes an older install, updates it with its own updater and checks that it still works. GitHub Actions runs both on Windows runners for every push, in this repo and in `LFTP4WIN-CORE`. Each repo is tested with the branch of the same name in the other repo when there is one, otherwise with `master`.

To run it yourself against a local `LFTP4WIN-CORE` checkout, including changes you have not committed:

```powershell
.\tests\Test-Install.ps1 -CorePath ..\LFTP4WIN-CORE
.\tests\Test-Compat.ps1 -CorePath ..\LFTP4WIN-CORE
```

Two more need no `LFTP4WIN-CORE` and install nothing. `Test-Features.ps1` runs the installer with a stand-in for Cygwin's setup, and tries bad zips, odd folder names and planted programs on it. `Test-Download.ps1` checks that bad downloads are refused.

```powershell
.\tests\Test-Features.ps1
.\tests\Test-Download.ps1
```

Only one install test runs on a machine at a time. A second one waits for the first to finish.

The installer reads two optional environment variables for this:

`LFTP4WIN_CORE_URL` - The `LFTP4WIN-CORE` zip archive to install instead of `master`.

`LFTP4WIN_UNATTENDED` - Set to anything to skip the pause at the end.

Start it with `--debug` as the first word after its name to see every command it runs. When Cygwin's setup fails, the installer ends with the exit code of that.
