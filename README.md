# LFTP4WIN Installer

This is a deployment tool that allows you to install a portable and configured Cygwin x64 installation to use with the [LFTP4WIN-CORE](https://github.com/userdocs/LFTP4WIN-CORE) solution.

The script is configured to install the required components automatically and you don't need to edit anything to get this to work out of the box. Just follow the installation instructions.

## Configuration

You do not need to change anything. To change a setting, open `LFTP4WIN-installer.cmd` in a text editor before you run it. The settings are the lines that start with `set`, between `CONFIG CUSTOMIZATION START` and `CONFIG CUSTOMIZATION END`, and the comment above each says what it does. There is one for a proxy, the packages, the mirror and the package cache, among others. Everything below them is the installer itself.

The updater does not use these settings. When it updates `LFTP4WIN-CORE` it also replaces `LFTP4WIN-installer.cmd` with the newest one, so keep a copy of your settings.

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

`LFTP4WIN-installer.cmd` - The main installation script. Running it again puts back the files that came with LFTP4WIN, also where you changed them, such as your WinSCP sessions and settings. Files that you added, such as keys and downloads, stay.

`LFTP4WIN-terminal.cmd` - Starts a local terminal session in the home folder and loads your key files via  `kageant` if keys files are present.

`LFTP4WIN-updater.cmd` - Updates Cygwin and `LFTP4WIN-CORE`, and keeps your settings in LFTP4WIN.

## Using LFTP4WIN

_Please use this [readme](https://github.com/userdocs/LFTP4WIN-CORE/blob/master/README.md) to understand how to properly use this solution._

Run the `Double Click Me - WinSCP Startup.cmd` to initialize the setup and start WinSCP.

All major features are handled by custom commands you can use once connected after configuring a session.

## Cygwin

Run the `LFTP4WIN-terminal.cmd` to access Cygwin bash via the ConEmu terminal.

In Cygwin your user name is that of your Windows account.

The first start downloads `apt-cyg`, a Cygwin `apt` style packet manager, when it is missing. It works once you have updated Cygwin with `LFTP4WIN-updater.cmd`, which adds a package it needs. Read more here.

<https://github.com/kou1okada/apt-cyg>

## Updating

Close the programs that run from the folder, then start `LFTP4WIN-updater.cmd`. It asks up to three questions. Press enter to take the default.

`Update Cygwin?` - `y` is the default. It updates the installed Cygwin packages.

`Open Cygwin package manager?` - `n` is the default. Answer `y` to add or remove packages. It is asked only when you update Cygwin.

`Skip downloading core files?` - `y` is the default, and leaves `LFTP4WIN-CORE` as it is. Answer `n` to update it: the newest version is downloaded from GitHub and unpacked over your installation. Your settings, keys and downloads stay.

## Moving the folder

You can rename the folder or move it somewhere else. Finish queued downloads first, and close the programs that run from it.

Then start LFTP4WIN once from its new place, with `Double Click Me - WinSCP Startup.cmd` or `LFTP4WIN-terminal.cmd`. That start puts right what still names the old place. This includes the scheduled `lftpsync` task and the folder it downloads to, when that is in the LFTP4WIN folder. A sync that is due before that start does not run.

The task is left alone when LFTP4WIN is still in the old place too, as with a copy, or when the drive it was on is not there. Use the WinSCP command `lftpsync setup` if the sync should run from the new place then. Use it too when a start says that it could not change the task.

A move from a folder that an older version was last started in is not noticed. Update first, start it once, and then move it.

An updater made by an older version stops in a folder with a `)` in its name. Give the folder a name without one for the update, and its own name back afterwards. Do not run the installer there for this: it resets your settings.

## What LFTP4WIN changes on your PC

LFTP4WIN is installed in its own folder. It makes no shortcuts and does not change `PATH`. It leaves these in Windows:

| What | When | How to remove it |
| :--- | :--- | :--- |
| A registry value with the path of the folder, under `Software\Cygwin\Installations` | Always. Cygwin writes it at each start. | `help\remove usb.cmd` or `help\remove from this pc.cmd` |
| A scheduled task named `lftpsync` | Only when you use the WinSCP command `lftpsync setup` | `help\remove from this pc.cmd` |

Run `remove usb.cmd` before you unplug a drive with LFTP4WIN on it. It also closes the programs of the folder. Run `remove from this pc.cmd` before you delete the folder, and then delete the folder yourself.

These can stay behind:

- The registry value of a place that the folder was in before. Run `remove usb.cmd` before you move the folder to avoid that.
- What Windows and the included programs note down for themselves, such as lists of recent files.

All LFTP4WIN folders on a PC share the one task. The last one that you set up is the one that runs.

### Who can read the folder

Your keys are in this folder, and so are the passwords that you save in WinSCP or for `lftpsync`. Anyone who can read the folder can use them. If other people use your PC, put LFTP4WIN in a folder that only you can open, such as one in your own user folder.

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
