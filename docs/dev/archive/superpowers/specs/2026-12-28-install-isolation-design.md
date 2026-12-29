# Install isolation design

> **Archived on 2026-12-29 with the workflow that produced it. Its decisions still stand:** it is the requirement for milestone 1 of `docs/dev/BACKLOG.md`. See `../README.md`.

- **Status:** approved by the owner on 2026-12-28, including the user-name change in 6.1
- **Date:** 2026-12-28
- **Repositories:** `LFTP4WIN` (the installer) and `LFTP4WIN-CORE` (the skeleton), both on `modernise`

## 1. Why

LFTP4WIN installs its own Cygwin into one folder. The owner wants that install kept to its folder, with no system-wide changes and no PATH changes, done the way Cygwin itself provides for wherever it can.

Today that is mostly true and nothing checks it. This design says what "isolated" means, adds a test that fails when it stops being true, and fixes what the test finds.

## 2. What "isolated" means

1. **Nothing outside the folder changes** when LFTP4WIN is installed, started or updated. That covers the registry, the user's and the machine's environment variables, shortcuts, scheduled tasks and the user's profile folder. There are two stated exceptions, in 7.7 and 7.9.
2. **Nothing outside the folder steers it.** A `HOME`, `PATH`, `CYGWIN` or similar variable that the user has set in Windows does not change where LFTP4WIN reads and writes.
3. **The folder can be moved.** Renamed or copied somewhere else, it starts and works with no repair step. The test proves this for a rename on NTFS. Another Windows user or PC is expected to work, because nothing in the folder keeps permissions of its own, but is not tested automatically.

## 3. What was measured

Measured on 2026-12-28 on two real installs made by `tests/Test-Install.ps1 -Keep`, on NTFS, as an ordinary user.

| Question | Result |
| :--- | :--- |
| PATH and environment | Already contained. The launchers set them for their own process only. No user or machine variable is written. |
| Home and temp | Already contained. `HOME` is the folder's `home`. `TMP` and `TEMP` are `/tmp`, which is `system\tmp`. |
| Registry, Cygwin setup | Setup overwrites `HKCU\Software\Cygwin\setup\rootdir` on every install and update. Its source has an option that stops this, `--no-write-registry` ("Don't write root installation directory to registry"). |
| Registry, Cygwin DLL | The first Cygwin process of every start writes one value under `Software\Cygwin\Installations`, in `HKLM` when it can and otherwise in `HKCU`. The code has no condition around it, so it cannot be turned off. The source says it is there so that `cygcheck` can list installs. |
| Permissions | 7,832 of 8,387 items under `system\` carry their own permissions with inheritance switched off. Setup writes them, and so does every Cygwin program that creates a file, because only `/cygdrive` is mounted `noacl`. |
| Root mounted `noacl` | Works. New files inherit the folder's permissions. `lftp`, `ssh`, `curl` and the `ssh-pageant` socket in `/tmp` all work. |
| Resetting permissions | `icacls system /reset /t /c /q` takes 6 seconds for 8,399 items, needs no elevation, leaves no item with its own permissions, and the programs still run. |
| User mapping from `nsswitch.conf` | With no `/etc/passwd` or `/etc/group`, and `passwd: db`, `group: db`, `db_home: env`, `db_shell: /bin/bash`, the user is the Windows account and both `HOME` and the account's home are the folder's `home`. The same holds on today's one-line mount table with the old `passwd` file still present. |
| The same, with `HOME` not set | The home becomes the Windows profile, `C:\Users\<name>`. So every entry point has to set `HOME`. |
| `db_home: /home` with a `/home` mount | Rejected. On today's mount table `/home` is `system\home`, so `ssh` would stop finding the user's `.ssh`. It also makes `~/..` the `system` folder, which `.core-cleanup`, `bash.bashrc` and the iperf3 report rely on being the install folder. |
| Folder moved, root line stale | Broken. `/` points at the old location and `/etc` and `/tmp` are not found. |
| Folder moved, mount table rewritten | Works, including a folder name with a space and an accented letter, when the space is written as `\040` and the file is UTF-8. |
| Root line malformed | Safe. Cygwin reports `invalid fstab option` and uses its default root. |
| Symlinks | Setup creates the 1,158 it needs as plain files with the system attribute. `ln -s` in bash creates a Windows reparse point instead. `xcopy` copies the first kind intact and turns the second into an empty file with no error. The installer creates one of the second kind, `system\lib\terminfo`. |
| Scheduled task | The WinSCP command "lftpsync setup" creates a Windows scheduled task named `lftpsync`. It finds `schtasks` at `/cygdrive/c/Windows/System32`, so it fails where Windows is not on `C:`. |
| `help/remove usb.cmd` | Force-closes every `WinSCP.exe`, `bash.exe`, `ssh.exe`, `notepad++.exe` and four others on the PC, whichever folder they run from. |

Not measured:

- Whether WinSCP, KiTTY, ConEmu and Notepad++ write to the registry while running. Each ships with its settings file beside it, which is how each is told to stay portable. The automated test does not open windows, so this stays a manual check (section 9).
- A folder on FAT or exFAT, a second Windows user, and a PC joined to a company domain.

## 4. Goals, non-goals and anti-goals

**Goals**

- A test, run by the `install` gate and on the Windows runner, that fails when an install, a first start or a move breaks section 2.
- Cygwin setup stops overwriting `setup\rootdir`.
- Nothing under the folder keeps its own Windows permissions.
- The folder survives being moved, with no rewrite of user files.
- One definition of the start-up environment, used by every way of starting LFTP4WIN.
- A way to remove the one registry value that cannot be prevented.

**Non-goals**

- Moving the launchers and the updater into the skeleton, the package list, and trimming the installer. Those are points 2 to 4 of the earlier outline and come after this.
- Replacing the skeleton's `/etc/bash.bashrc` with files in `/etc/profile.d`. It is not a leak, and shells that do not read `profile.d` would lose LFTP4WIN's functions. This was in the proposal and is dropped here.
- The security settings the skeleton ships (`ssl:verify-certificate false` in `lftp.conf`, `--insecure` in `.curlrc`). Worth a look, but a separate subject.
- Where the bundled Windows programs put their temporary files.
- Paths containing `%`, `^`, `&` or `!`. The launchers do not handle these today either.
- An install made with `INSTALL_LFTP4WIN_CORE=no`. It keeps working (7.2) but has no skeleton, so section 2 is not promised for it.

**Anti-goals**

- Breaking an install that is already in use. Its launchers and updater were written when it was installed and are never replaced.
- Needing administrator rights, or stopping double-click from working.
- Touching another Cygwin install's files, processes or registry values.

## 5. Constraints

- An install in use fetches `master` of both repositories, with its old `LFTP4WIN-terminal.cmd`, `LFTP4WIN-updater.cmd` and `system/portable-init.sh`. Only what the skeleton ships reaches it, and not the files in `system/.core-update-excludes`, which include `home`, `ConEmu.xml`, `WinSCP.ini` and VSCode's `settings.json`.
- The three generated files are written by `echo` lines in `LFTP4WIN-installer.cmd` and need `cmd` escaping.
- Batch files stay CRLF.
- Cygwin reads `/etc/fstab` and `/etc/nsswitch.conf` once, in the first process of a start. So the mount table must be right before any Cygwin program runs, and `cmd` has to write it.
- A root line in `/etc/fstab` needs the folder's full Windows path and the `override` option. There is no relative form.
- `home/..` is the install folder, and shipped scripts and users' own scripts may rely on it.

## 6. Approaches

### 6.1 Who the user is inside Cygwin

| | A. Cygwin's own mapping (picked) | B. Keep the fixed `LFTP4WIN` user |
| :--- | :--- | :--- |
| How | `/etc/nsswitch.conf` with `passwd: db`, `group: db`, `db_home: env`, `db_shell: /bin/bash`. No `/etc/passwd`, no `/etc/group`. | `/etc/passwd` and `/etc/group` rewritten at every start with the current Windows user's SID, as now. |
| Moved to another user or PC | Nothing to rewrite. | Wrong until the next start rewrites it. |
| Written at start | Nothing. | Two files, every start. |
| User name inside | The Windows account name. | `LFTP4WIN`, everywhere. |
| Cost | `whoami`, and the name `ssh` offers a server when none is given, change from `LFTP4WIN` to the Windows name. An entry point that forgets to set `HOME` lands in the Windows profile, where B would use the last path written. A PC joined to a company domain may ask the domain for group names. | Not Cygwin's recommended route: its guide calls these files something to keep only for "very specific needs". |

**Picked: A**, because the owner asked for Cygwin's own way and it removes a rewrite at every start. The test guards the `HOME` risk (7.1). **This is the one choice in this document that changes something a user can see, so it needs the owner's explicit yes.** If the fixed name matters, B stays and gains `passwd: files` and `group: files`, so that Cygwin does not also ask Windows.

With A, the installer's `LFTP4WIN_USERNAME` setting has no effect and is removed.

### 6.2 Permissions

| | A. `noacl` root and a reset (picked) | B. Reset only | C. As now |
| :--- | :--- | :--- | :--- |
| How | Mount `/` with `noacl`. Reset to inherited permissions after Cygwin setup has run. | Reset after setup has run. | The user runs `help/troubleshooting - ownership.cmd` when it breaks. |
| Result | Nothing under the folder has its own permissions. | Every file Cygwin creates later gets its own again. | 7,832 items with their own permissions. |
| Cost | `chmod` does nothing inside the install. It already does nothing in `home`, which is reached through `/cygdrive` today. | | A folder moved to another PC can be read-only to its new user. |

**Picked: A.**

### 6.3 The registry value the DLL writes

| | A. Allow it, and offer removal (picked) | B. Remove it when the launcher ends | C. Ignore it |
| :--- | :--- | :--- | :--- |
| How | Name it as an exception. A helper removes this install's value on request. | The launcher deletes the value after starting. | |
| Problem | One value stays while the install is in use. | The launcher ends while WinSCP and the terminal still run, and the next Cygwin process tree writes it again. | Fails the owner's aim with no answer. |

**Picked: A.** It is the only one that does what it says.

### 6.4 Where the start-up definition lives

| | A. One file in the skeleton (picked) | B. Generated by the installer | C. As now |
| :--- | :--- | :--- | :--- |
| Reaches installs in use | Yes, on their next update. | No. | No. |
| Copies of the definition | One. | One, but frozen at install time. | Five, which disagree. |

**Picked: A.**

## 7. The design

### 7.1 The isolation test

Built first, so that it fails on today's code for the reasons in section 3.

`tests/Test-Install.ps1` takes a snapshot before the install and compares after the first start:

| Watched | Allowed change |
| :--- | :--- |
| Every value under `HKCU\Software\Cygwin` and `HKLM\SOFTWARE\Cygwin` | One new value under `Installations`, in either hive, whose data is this install's `system` folder. |
| `HKCU\Environment` and the machine's environment key | None. |
| Scheduled task names | None. |
| Shortcuts on the desktop and in the Start menu | None. |
| A named list of files and folders in the user's profile: `.bash_history`, `.bashrc`, `.bash_profile`, `.profile`, `.inputrc`, `.minttyrc`, `.ssh`, `.gnupg`, `.cache`, `.config`, `.local`, `.lftp`, `.lftprc`, `.curlrc`, `.wget-hsts`, `.lesshst` | None created, none modified. |

It then checks the inside of the folder:

- No item under the install folder has its own permissions.
- No item under the install folder is a reparse point.
- `/etc/passwd` and `/etc/group` do not exist.
- `mount` shows `/` with `noacl`.
- In a login shell: `id -un` is the Windows account, `HOME` and the account's home (`getent passwd`) are both the folder's `home`, `PATH` has no `/cygdrive` entry, and `TMP` is `/tmp`.

**Outside steering.** The first start runs with `HOME`, `PATH`, `CYGWIN`, `XDG_CONFIG_HOME`, `LFTP_HOME`, `CURL_HOME`, `BASH_ENV` and `ENV` set to values that point elsewhere. The checks above must still hold, and none of those values may be visible inside.

**Entry points.** Every batch file the skeleton ships that starts a program from `system\` calls the start-up file first. The test reads the files to check this; it does not open them.

**Move.** The test renames the install folder to a name with a space and an accented letter, starts it again through the start-up file, and checks that `lftp --version` runs, the home files are there, and a new file in `/tmp` has no permissions of its own.

**Removal.** The test runs the helper from 7.8 and checks that no `Installations` value names the folder it ran in. It then removes the value the rename left behind, which is the test's own.

The test starts Cygwin only through the start-up file from 7.2, never with an environment of its own. It never runs `help/remove usb.cmd`.

### 7.2 One start-up file

A batch file in the skeleton's `system` folder that every entry point calls before it starts anything from `system\`. It:

1. Works out the base and root folders from its own location.
2. Sets `PATH` to the install's `bin` only, sets `HOME` to the folder's `home`, sets `CYGWIN=winsymlinks:sys`, and clears the variables in the "outside steering" list.
3. Writes `/etc/fstab` (7.3).

`USERNAME`, `GROUP`, `GRP` and `SHELL` are no longer set, unless the builder finds a script that reads them.

After the call `PATH` holds only Cygwin's `bin`, so a batch file that goes on to use a Windows tool calls it by full path under `%SystemRoot%\System32`.

Entry points that call it:

- the generated `LFTP4WIN-terminal.cmd` and `LFTP4WIN-updater.cmd`;
- in the skeleton, `Double Click Me - WinSCP Startup.cmd`, `automation/1` and `2`, `system/scripts/lftpsync.cmd`, and `help/start - vscode.cmd`, whose terminal is the install's `bash`.

Three cases that do not go through it:

- **The installer** runs Cygwin programs before the skeleton is unpacked. It keeps its own `set` lines, and gains `CYGWIN=winsymlinks:sys`. What it creates before the mount table exists gets its permissions reset at the first start (7.5).
- **The generated launchers, when the start-up file is missing.** They fall back to setting `PATH` and `HOME` themselves. This keeps `INSTALL_LFTP4WIN_CORE=no` working, and keeps a new installer working with a skeleton that does not have the file yet.
- **The `Bash::bash` task in `ConEmu.xml`** sets `HOME` and `PATH` itself, to the same values. It is left as it is, because updates never replace that file. It gets `CYGWIN` from the entry point that started ConEmu.

### 7.3 Mount table

Written by the start-up file, in `cmd`, on every start, before any Cygwin program runs:

```
<root> / ntfs override,binary,noacl 0 0
none /cygdrive cygdrive binary,noacl,posix=0,sparse,user 0 0
```

`<root>` is the full Windows path of `system`, with forward slashes and each space written as `\040`. The file is UTF-8 with LF endings.

It is written on every start because a line naming an old location breaks the install (section 3). Today's launchers already rewrite the file on every start.

The home folder is not mounted. It is reached through `/cygdrive` as now, which is already `noacl`, and `home/..` stays the install folder.

### 7.4 Identity

- The skeleton ships `system/etc/nsswitch.conf` with the four lines from 6.1.
- The installer stops writing `/etc/passwd` and `/etc/group`, and loses `LFTP4WIN_USERNAME`.
- The generated `portable-init.sh` stops rewriting them.

### 7.5 Permissions

- The root is mounted `noacl` (7.3), so Cygwin programs stop writing permissions.
- Cygwin setup still writes them. So permissions under `system\` are reset to inherited whenever setup has run since the last reset. The reset is `icacls <root> /reset /t /c /q`, as the folder's owner.
- This lives in the skeleton, in a place that installs in use already run at start, so they get it too. `system/.core-cleanup` is one: the old `portable-init.sh` sources it on every start.
- It must not run on every start, because it takes 6 seconds. Comparing a marker file with `/etc/setup/installed.db` is one way to tell.
- A failure is ignored, so a folder on FAT or exFAT, which has no permissions to reset, starts normally.
- `help/troubleshooting - ownership.cmd` stays, for a folder that arrives owned by someone else. It quotes its path twice today and so fails on a folder name with a space; that is fixed.

### 7.6 Symlinks

- The start-up file sets `CYGWIN=winsymlinks:sys`, so every symlink made later is a plain file that survives a copy.
- The installer's own `ln -fsn ../usr/share/terminfo /lib/terminfo` runs with the same setting.
- Setup already creates this kind and needs no option.

### 7.7 Registry

- Both calls to Cygwin setup gain `--no-write-registry`: the one in the installer and the one in the generated updater. The plan's first step confirms the option against `--help` from the setup program the installer downloads.
- The `Installations` value is the first stated exception. It is written by Cygwin itself, holds one path, and is removed by 7.8.
- If LFTP4WIN is started elevated, the value goes to `HKLM` and the helper cannot remove it without elevation. The helper says so.

### 7.8 Removing what is left

A new batch file in `help`, which starts nothing from Cygwin and uses Windows tools only. It prints what it did:

1. Remove the `Installations` value whose data is this folder's `system` path. Only that value. Values for other folders are left alone, including stale ones.
2. Remove the `lftpsync` scheduled task if it exists and runs from this folder.

`help/remove usb.cmd`, which exists for "before you unplug", calls it as its last step. That file also changes: it closes only programs running from this folder, where today it closes every program of those names on the PC.

Moving the folder without running the helper first leaves the old location's value behind. The README says so.

### 7.9 Scheduled task

The second stated exception. It is created only when the user runs the "lftpsync setup" command, and is removed by `automation/5` or by 7.8.

- The extension finds `schtasks` with `cygpath -S` in place of `/cygdrive/c/Windows/System32`.
- The task keeps the single name `lftpsync`, so existing tasks and the `automation` scripts keep working. Two installs on one PC therefore still share one task.
- The README names it as the one system-level change LFTP4WIN can make, and how to undo it.

## 8. Installs already in use

| Change | Reaches them on their next update | Does not |
| :--- | :--- | :--- |
| `nsswitch.conf` | Yes. The user name becomes the Windows account, and the home stays right (measured). Their old `portable-init.sh` keeps writing `/etc/passwd` and `/etc/group`, which are now ignored. | |
| Start-up file, for `Double Click Me` and the other skeleton entry points | Yes: `noacl` root, symlink type, protection from outside variables. | |
| Permission reset | Yes. | |
| The removal helper, `help/remove usb.cmd` and the `schtasks` path | Yes. | |
| `--no-write-registry` | | Their updater is never replaced. |
| `LFTP4WIN-terminal.cmd` | | It keeps writing the old one-line mount table and does not clear outside variables. |

On such an install, the first entry point started decides the mount table for that session. Either table works.

Because of that, the gates gain a compatibility check: an install made by the `master` installer and updated to the skeleton branch still starts from its old `LFTP4WIN-terminal.cmd` settings, runs `lftp`, and has the folder's `home` as the account's home. It uses the same lock as the install test.

Moving the launchers into the skeleton, the next milestone, closes the two gaps in the right-hand column.

## 9. Manual check

Not automated, because it needs windows open. Once, on a clean user account:

1. Export `HKCU\Software`.
2. Start WinSCP from `Double Click Me`, open the terminal, open KiTTY and Notepad++ from WinSCP, and close them.
3. Export again and compare.

Any new key is a finding for the owner. Fixing one is outside this design.

## 10. Order of landing

Nothing is pushed, and pushes are the owner's decision. Proposed order:

1. The installer's four existing commits (the install test and the tooling). To confirm first: the test passes against the skeleton's `master`.
2. The skeleton's isolation changes. Old launchers with the new skeleton must work, and the compatibility check proves it.
3. The installer's isolation changes.

The fallback in 7.2 means step 3 would also work before step 2, so the order is a preference and not a trap.

## 11. Calls made here, for the owner to check

- Identity follows Cygwin's own mapping, so the user name changes (6.1). **Needs your yes.**
- The `bash.bashrc` item from the proposal is dropped (section 4).
- `help/remove usb.cmd` closes only this folder's programs (7.8). Someone who relied on it closing every WinSCP on the PC will notice.
- The scheduled task stays, with one name (7.9).
- The removal helper touches only this folder's registry value (7.8).
- `INSTALL_LFTP4WIN_CORE=no` keeps working but is outside the promise (section 4).
- No `/home` mount: home is found from `HOME`, so every entry point must set it (section 3, 7.1).
- The watched list in the user's profile is a fixed list of names (7.1).
- A second install per gate run, for the compatibility check (section 8). It adds about five minutes.

## 12. Left to the builder

- The names of the start-up file and the removal helper, and how `cmd` writes UTF-8 and escapes the path.
- How the reset knows that setup has run.
- How the compatibility check applies the new skeleton to an old install.
- Whether any script still reads `USERNAME`, `GROUP` or `SHELL`.
- How `help/remove usb.cmd` finds the programs that run from its own folder.
- The order of work inside each repository, test first.

## 13. Sources

- Cygwin User's Guide, "The Cygwin Mount Table" and "POSIX accounts, permission, and security": <https://cygwin.com/cygwin-ug-net/using.html>, <https://cygwin.com/cygwin-ug-net/ntsec.html>
- Cygwin FAQ, 2.3, 2.20, 2.24 and 4.20: <https://cygwin.com/faq.html>
- Cygwin setup source, `install.cc`, `mount.cc` and `res/en/res.rc`, read on 2026-12-28 from the maintainer's mirror: <https://github.com/jon-turney/cygwin-setup>
- Cygwin DLL source, `winsup/cygwin/mm/cygheap.cc`, `init_installation_root`: <https://github.com/cygwin/cygwin>
- The `env` schema of `db_home` could only be partly read from the guide, so its behaviour here comes from the measurement in section 3.
