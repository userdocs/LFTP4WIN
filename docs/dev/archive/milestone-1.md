# Milestone 1: what was found, decided and tried

The ledger's sections on items 1 to 8, as they were on 2027-01-01, newest first. Moved here in item 8, unchanged. Where this and the design in `superpowers/specs/` differ, this holds. "Nothing is run on the PC" and the other rules that still stand are in `AGENTS.md`.

Where the design was left:

- 6.1, the home folder: `nsswitch.conf` holds the path itself, written at every start (item 4).
- 6.4 and 7.2, one start-up file for every launcher: there is none. The chain was streamlined in place (item 5).
- 7.3, the full path in `fstab`: the table names no folder (item 5).
- 2, starts leave scheduled tasks alone: after a move, a start puts this install's own task right (item 6).
- 7.8, unplugging deletes the task: a second helper does that (item 7).

## Item 8: what was found, and the direction

- **Phase 3, decided by the owner on 2027-01-01:**
  - **Every wrong statement found is corrected, in both repositories**, older ones too. What is right is not rewritten, and ConEmu stays as it was set aside.
  - **The gates `lock` and `actions` join the GitHub workflows.** They ran in none.
  - **Taken along:** the missing quotes in the skeleton's `automation/6`; a check on GitHub that the skeleton's branch zip leaves the developer files out; the registry values of early test installs on the owner's PC, listed first and deleted only after a yes.
- **Found by reading on 2027-01-01, nothing run.** Wrong, in the skeleton unless named:
  - `docs/lftp-mirror-automation-using-task-scheduler.md` and `automation/readme.md`, line 25: an empty download folder means `/Download`. `lftpsync.sh` mirrors into `"$local_dir/"`, which is then `/`, the `system` folder.
  - Installer's `README.md`: the updater asks two questions and always updates the skeleton (it asks three, and skips the skeleton by default); four settings are all there is; a reinstall resets everything; `apt-cyg` is installed and ready.
  - `docs/updating.md`: replace WinSCP and KiTTY by hand (the next skeleton update puts the shipped ones back); tasks are never changed; `LFTP4WIN-update.cmd`, also in `docs/getting-started.md`.
  - `docs/scripts.md` names three scripts that are not there. `docs/commands.md:71` names a wrong report path. `docs/functions.md` names three of nine extensions. `docs/introduction.md:11` says 100% self contained.
  - The three help texts: the name of the Notepad++ starter, and that only programs under `system` are closed. `docs/help-how-to-use.md` ends with a warning that belongs to no file.
  - **Missing** in the installer's `README.md`: what LFTP4WIN changes on a PC; the two helpers; the Cygwin user is the Windows account; the folder should be readable by its user only; an update of the skeleton replaces `LFTP4WIN-installer.cmd` with its settings; the updater does not use those settings. Elsewhere: all installs share one task; the ownership helper resets permissions.
  - **For agents:** both `AGENTS.md`, both `CLAUDE.md` and both skills tell an agent to run the gates on the PC. They call the design the requirement without saying where items 4 to 7 left it (6.1, 6.4, 7.2, 7.3, 7.8).
  - VSCode stays portable: the skeleton ships its `data` folder.
- **Done on 2027-01-01:** the 10 registry values of early test installs on the owner's PC are deleted, after a yes to the list. The other 20 are as they were.
- **Phase 4, the proposals of 2027-01-01.** In both, the README gets the section on what LFTP4WIN changes on a PC and who should be able to read the folder; every wrong statement is corrected; both `AGENTS.md`, `CLAUDE.md` and skills say that tests run on GitHub only; this ledger keeps about 40 lines and the finished items move unchanged to `docs/dev/archive/milestone-1.md`; `lock` joins the matrix, `actions` and the check of the branch zip get a job.
  - Smallest: each wrong line is corrected where it stands, and the copies stay, with a rule to change them together. No test for documents.
  - Each fact once: the help and task scheduler pages of the site include the readme files from `master`, and the README loses its copy of the settings. A test looks up every file name that a document names. The includes cannot be seen working before `master` has them. The test would have caught about a third of the mistakes and needs a list of exceptions.
  - **Recommended:** the smallest, with two copies taken out where that is safe: `downloads/readme.md` becomes two lines that point to the help, and the README points to the comments in the installer in place of repeating the settings.
- **Phase 6, findings of 2027-01-01, both branches read whole. Each was checked in the code.** Older than the milestone, and so also in `master` now, are 1, 2, 4 to 7 and most of 8.
  1. **A start can delete files outside the install.** `.core-cleanup` runs `rm -rf` on `../docs`, `../README.md`, `../LICENSE.txt` and `../.gitattributes`, from the current folder. With a `cd` in the user's `~/.bashrc`, or `CHERE_INVOKING` set in Windows and an old launcher, that is a folder of the user. Name the install folder in full instead.
  2. An update of the skeleton deletes `.gitattributes`, `LICENSE.txt` and `README.md` in `home` (or where a `cd` went), also when the download failed: `portable-init.sh`, its `rm -f` line.
  3. A new install with `INSTALL_LFTP4WIN_CORE=no` over one that has the skeleton writes a `portable-init.sh` that no longer runs `.core-cleanup`: no update, no reset of permissions, nothing put right after a move.
  4. Without the skeleton the updater still offers to update it, replaces the installer and its settings, and reports success.
  5. Documents say that `0` for the two sync settings means `lftp.conf`. It means one file at a time, not split.
  6. An update replaces `shortcuts.xml`, `contextMenu.xml` and `toolbarIcons.xml` of Notepad++, which the user may have changed.
  7. `.gitignore` of the skeleton ships to users.
  8. Small: the updater says "not signed" when the check could not run; two comments in the installer's settings (the package cache, `procps-ng`); a table of failures in the summary of the passing `lock` job; no word when a start moves the task, which a copy started first can take over; a stale pointer in the backlog.
- **The owner's decision of 2027-01-01:** all eight are fixed, tests first, and the WinSCP layer is left alone. So the comment about `0` in `system/scripts/lftpsync-config.sh` stays wrong.
- **What came of it.** Every new check of the code failed on GitHub before its fix.
  - 1: `.core-cleanup` names the install folder in full, from Cygwin's root, and deletes there only when the folder's `home` is the one in use. 2: `portable-init.sh` has its download in `/tmp` and deletes only that. 3: the parts for the skeleton are written whenever `system/.core-installed` is there. 4: the updater asks about the skeleton only then.
  - 5: an empty setting leaves `lftp.conf` as it is, shown with `lftp` itself. 6: the three files are on the exclude list, so they are kept from the second update on. 7: `.gitignore` has its `export-ignore` line, and the zip check refuses any other hidden file at the top. Installs in use keep theirs: it harms nothing, and the user may have added to it.
  - 8: the updater says "could not be checked" when it could not look, both comments are right, `lock` writes no summary of failures, and a start says when it moved the task. That a copy can take the task over is in the backlog's loose ends.
- **The review of these fixes**, by three fresh agents, found two faults in them, both fixed after a test that failed: a variable named `ERRORLEVEL` in Windows hid the exit code of the signature check, so an unsigned setup program would have run; and with `system` a link to another place, the files beside that place were deleted.

## Item 7: what was found, and the direction

- **Phase 3, decided by the owner on 2027-01-01:**
  - **`help/remove usb.cmd` keeps the schedule.** It closes this folder's programs and removes its registry value. A separate helper, for getting rid of LFTP4WIN, also deletes the `lftpsync` task. This changes design 7.8, where unplugging deleted the task too.
  - **Agreed by name:** `system/applications/winscp/winscp_lftpsync_setup.WinSCPextension.sh` is changed so that it finds the task tool without a fixed `C:`, and so that ONLOGON works. Only the lines that call the task tool and the message after them. No other file of the WinSCP layer.
  - **`remove usb.cmd` asks one yes/no question, and only when `lftp` or WinSCP of this folder is running**, because closing them cuts off a download.
- **Phase 4, the proposals of 2027-01-01.** In all of them `remove usb.cmd` is batch with a PowerShell part, like the ownership helper; a second, tiny file calls it with a switch that also deletes the task; only programs under `system\` are closed; the question is answered with `y` or nothing happens; the task tool is found with `cygpath -S`; and the new checks run on GitHub only, after the outside compare.
  - Smallest: the helper puts a marker file in its own `system`, and a program, registry value or task is this install's when the marker is found above its path. No path is compared, so links, `subst`, a drive root and `LFTP4WIN2` need no care. Everything is stopped by force, up to ten rounds.
  - Most robust: paths are resolved through Windows with `Add-Type`. Programs are asked to close first, editors are never forced, and the password files that a forced stop leaves (`home\lftpvar.txt`, `system\tmp\.password`) are deleted.
  - **Chosen by the owner on 2027-01-01, small and careful:** the smallest, with those three things of the robust one.
  - The plan of December: a `.ps1` in `system` and two callers. It compares text, so a link or a drive root goes wrong, and it forces everything.
  - **To try on GitHub first:** an ONLOGON task for a user who is no administrator, for their own account only, with `schtasks /RU`, `/XML` and the COM interface; the path Windows gives for a program started through `subst` or a junction, and for one that runs as administrator; a copied `ping.exe`.
- **Shown on GitHub on 2027-01-01, and built that way:**
  - **ONLOGON without administrator rights:** `schtasks /SC ONLOGON` is refused in every form, because it makes a task for the logon of any user. A task that names the user is allowed, from a file (`/XML`) or through COM. The extension writes that file to `/tmp` and deletes it again. It holds the path as numbers, because `schtasks` garbles an accent in such a file.
  - Windows gives the path a program was started by, with the junction or the `subst` letter in it. The marker is found through both.
  - A process with its administrator group switched off by `runas /trustlevel:0x20000` still sees the path of an administrator's program and can close it, so that trial does not show what a real standard user sees. The helper therefore names programs whose path Windows does not give.
  - `CloseMainWindow` works on the runner: a window can refuse to close, and then stays.
- **Phase 6, findings of 2027-01-01. The owner had all ten of them fixed the same day, tests first:**
  1. WinSCP is closed and the editor left open with "Save your work". WinSCP uploads what is saved there only while it runs, and deletes its copy at the next start (`WinSCP.ini`), so that edit is lost. Nor does the question name WinSCP's own editor. **Agreed by the owner:** the helper changes nothing while an editor of this folder is open.
  2. Notepad++ closes without asking and keeps unsaved text inside the install (`isSnapshotMode`). The help texts say it stays open, and "remove from this pc" says to delete the folder.
  3. `system\scripts\queue\runjobs.sh` holds the password of a queued job too, and stays after a forced stop.
  4. A password file that cannot be deleted stops the rest: the registry values stay.
  5. Started in this folder's own ConEmu or mintty, the helper closes itself half way.
  6. "Nothing of this folder is left in Windows" and "is running" say too much: a value or task of an older place or drive letter, a program in `downloads`.
  7. An editor of another signed-in user is forced to close.
  8. Started as another administrator, the user's own registry value stays. A network folder (`\??\UNC\`) is never matched.
  9. The reset of "lftpsync setup" says there is no task when Windows only refused to show it.
  10. Tests: not tried are a start without administrator rights, programs that start others, and the question for WinSCP alone. The new stage should run only where the sync stage does, and should not empty `setup` or delete a folder beside the install that it did not make.
  - **What came of it:** a review of the fixes found two small gaps and a missing test, fixed too: an editor opened while the helper closes things is not forced either.
  - The helper refuses to run in a terminal of its own folder, closes lftp and WinSCP only after a yes, and goes through the registry of every user who is signed in.
  - **`[IO.File]::Create(path, size, DeleteOnClose)` makes the marker**, so Windows deletes it also when the helper is cut off. `New-Object IO.FileStream` with text for the options takes another constructor, or none.
  - Cygwin lets the same user delete its value under `HKLM` without administrator rights (GitHub).
  - In a test, `Set-Acl` does not find a key under `HKLM:` that is there, and `-Path` with a `*` finds nothing in a folder with brackets in its name.
  - Not tried: a real standard user, another user who is signed in, real windows of WinSCP, ConEmu, Notepad++ and VSCode, and an editor opened while the question waits.
  - Not confirmed: closing ConEmu while a queued download runs may drop that job from the queue. The cross of the window should do the same today.
- **Found by reading on 2027-01-01, nothing run:**
  - Our own code leaves three things outside: the `Installations` value, written again at each start; `setup\rootdir` from installs made before item 1, which their updaters still write; and the task, when the user makes one.
  - The registry holds the real path, with junctions followed. `/.install-place` holds the same after a start. `Move-SyncTask` in `.core-cleanup` has the test for whose task it is.
  - The one task name is shared by all installs: "lftpsync setup" takes another install's task over, and its reset and `automation/5` delete it, without looking.
  - Portable programs may leave something of their own, such as jump lists and `HKCU\Console\ConEmu`. Nothing tests that, because no test opens a window.

## Item 6: what was found, and the direction

- **The owner's words of 2027-01-01, asked about the paths that go stale after a move:** "all these paths should be relative to the location of the folder?" So every path to something in the install is relative to it where that is possible.
- **Agreed by the owner on 2027-01-01, by name:** `system/applications/winscp/winscp_lftpsync_setup.WinSCPextension.sh` is changed to store a download folder inside the install as a relative path. No other file of the WinSCP layer is changed.
- **The owner's words of 2027-01-01, on the sync:** "how can we make sure if a folder was move the sync is fixed automatically". So the first start from a launcher after a move puts the `lftpsync` task and a saved download folder right, and only when the task is this install's own. The proposals say how. It changes design 2, whose point 1 has starts leave scheduled tasks alone.
- **Told to the owner, who has not objected:** the recycle bin helper is removed.
- **Phase 4, the proposals of 2027-01-01.** In all of them the installer resets before the first start, `.core-cleanup` resets at the next start after setup has run, `system\tmp` keeps what is in it, the updater's three `echo` lines are fixed, and PowerShell's `Set-ScheduledTask -Action` moves the task when it names the old folder and nothing is there any more.
  - Smallest: an empty marker for the reset; the old place is read from `nsswitch.conf` before it is rewritten. One try for the task. A folder with a `#`, and a reinstall after a move, lose the old place.
  - **Chosen by the owner on 2027-01-01, one small file:** the same, but the marker holds the folder's path, so one file serves the reset and the move, and the task is tried again at the next start when it failed.
  - Most robust: two files, one with the volume and file number of the folder, so that a changed drive letter is seen too; after a move it also resets the folder itself, and with that what a user set there.
  - The download folder is stored as `local_dir=''"$HOME"'/../downloads/'`, which does not depend on the current folder. Tried as text: names with a space, a quote, an accent, brackets and `&`, inside and outside the install. The robust proposal's own line had one quote too many.
- **Shown on GitHub on 2027-01-01, and built that way:**
  - **`icacls /t` goes through links, with `/l` too.** So `Reset-Permission` looks for links first and does a folder that holds one item by item. It stands in the installer and in `.core-cleanup`; a test keeps the two equal.
  - **`Set-ScheduledTask` fails on a monthly task** and changes the version of others. The scheduler's COM interface (`RegisterTaskDefinition`) changes the path alone, in 0.1 seconds, without a password, also with the administrator group switched off by `runas /trustlevel:0x20000`.
  - A task starts well in a folder with a space, brackets and an accent.
  - 7,833 items have permissions of their own after an install, and about 130 after an update that changes nothing. The reset takes under two seconds there. Setup writes `/var/log/setup.log.full` at the end of every run, so a start compares that with `/.install-place`.
  - `/.install-place` holds the folder of the last start, and its time is that of the last reset. The installer makes it empty. A failed change of the task leaves the old folder in it, so that the next start tries again.
  - Windows gives a new folder a rule for its owner that is not marked as inherited, where the folder above has one for CREATOR OWNER. That is not Cygwin's, and the check does not count it.
  - In a test, `Start-Process -WorkingDirectory` takes `[x]` for a wildcard.
- **Phase 6, findings of 2027-01-01. The owner had all nine of them fixed the same day**, and a review of the fixes found two more, fixed too. What came of it:
  - **Files that Windows refuses to reset are tried once only**, so that not every start is slower for nothing. The owner agreed. A reset that could not run at all, as with no PowerShell, is tried at each start.
  - **The ownership helper** takes `Reset-Permission` from `.core-cleanup`. `takeown /skipsl` does stay out of junctions. At the root of a drive it does the install's own folders only, and none that is a link.
  - **At the root of a drive, only `downloads` and `home` count as inside the install** for the sync's download folder.
  - **`lftpsync-config.sh` is written beside the old one and then moved over it.** When that fails, the task is left for the next start as well.
  - **The updater resets permissions itself where there is no `.core-cleanup`**, which is an install without the skeleton.
  - **On GitHub, Cygwin lets what it starts look into every folder**, because it runs as administrator. So a folder that cannot be read is tested in `Test-Features.ps1`, where the installer runs by itself.
  - In a batch file, `%~f0` is worked out from the current folder when the file was started by a relative path. Read it before the folder changes.
  - Not tried: a task that has a saved password. The change should be refused, and each start then says so until "lftpsync setup" is run.
- **Not put right after a move:** a sync that is due before the first start, a USB drive that only changed its letter, jobs still in the queue, a move from a folder last started by an older version.
- **How it was before item 6, found by reading:**
  - Cygwin's setup gives every file it writes permissions of its own, with inheritance off (`win32.cc`, `SE_DACL_PROTECTED`). No option stops it, and with `--root` it does not read `fstab`. So a reset has to follow it.
  - After the installer's setup, what runs is on `noacl`. So the installer can reset before the first start, with no marker. The updater runs setup again. Installs in use are reached by `system/.core-cleanup` only, which runs at every start and so needs a marker. Whether setup always writes `installed.db` anew is not known.
  - **The updater stops in a folder with `)` in its name:** three `echo` lines inside blocks print the path unquoted. The updaters in use have that too and are never replaced.
  - `help/troubleshooting - ownership.cmd` quotes the path twice. `help/troubleshooting - ownership - recycle bin.cmd` takes over everything in `C:\$Recycle.Bin`, outside the install, and does not check that it got there.
  - Right after a move, or put right by the next start from a launcher: `fstab`, `nsswitch.conf`, `setup.rc`, setup's own links.
  - Not right after a move: the `lftpsync` task, which Windows keeps with a full path; `local_dir` in `system/scripts/lftpsync-config.sh`; jobs still in the queue; recent files of Notepad++, WinSCP and VSCode.
  - `lftpsync.sh` should run with `home` as its current folder, because ConEmu's task opens there, so `../downloads` should work as its `local_dir`.

## Item 5: what was found, and the direction

- **The owner's words of 2027-01-01:** the installer's one job is a portable Cygwin with nothing system-wide, so the Cygwin environment has to be configured before the user ever runs it. The installer starts that, mostly through `portable-init.sh` and the files from the skeleton. The owner is open to improving it.
- **Chosen by the owner on 2027-01-01: streamline the chain, with no new file.** This replaces design 6.4 and 7.2, which asked for one start-up file that every launcher calls.
  - The installer writes the whole mount table once, naming no folder, and the skeleton ships the same file. The launchers lose their `fstab` block and its `sed` step.
  - `system/.core-cleanup` puts the table right in installs whose old launcher still writes one line.
  - The launchers set `CYGWIN=winsymlinks:sys` and clear `XDG_*`, `LFTP_HOME`, `CURL_HOME`, `BASH_ENV`, `ENV` and `CHERE_INVOKING`. `GROUP` and `GRP` go, `SHELL` stays.
  - `system/etc/bash.bashrc` does the same for login shells, so the scheduled sync has it with `lftpsync.cmd` unchanged. `help\start - vscode.cmd` is not changed either.
- **Read in Cygwin's `mount.cc`, and shown to work on GitHub on 2027-01-01, also in a renamed folder:**
  - A root line needs no path: `/ / ntfs override,bind,binary,noacl 0 0`. `bind` looks `/` up in the table so far, which has the folder of the DLL, and `override` lets it replace that entry. Such a file stays right after a move, and needs no care for spaces and accents. It departs from design 7.3, which writes the full path at every start.
  - The design's two lines leave `/usr/bin` and `/usr/lib` without `noacl`: Cygwin adds those two by itself, with no such flag. They need lines of their own.
  - `fstab` is read by the first process, and the others share its table, so a second start does not see a changed file.
- **Phase 6, findings of 2027-01-01. The owner had all of them fixed the same day, after a trial of `/tmp` on GitHub:**
  - **`/tmp` has a line of its own, with permissions.** On `noacl`, `mktemp -d` gave 755 and not 700, and tmux should refuse its folder. The line needs `override` and `acl`: with `bind,binary` alone Cygwin copies the flags of `/`. It is as it was before item 5.
  - **The socket of `ssh-pageant` was never private** in a folder that other users can read: `BUILTIN\Users` could read it with the old table too. Item 5 neither caused nor cures that. It is under "Loose ends" in the backlog.
  - **On a `noacl` mount `mkdir -m 700` fails** and makes the folder all the same; `chmod` and `tar` work.
  - **A file written by its Windows path never gets permissions from Cygwin** (`path.cc`, and a check), so the setup program that an updater downloads to `system\tmp` can be run.
  - `bash.bashrc` clears the variables in login shells only. A shell opened in another keeps what `~/.bash_profile` has set; two WinSCP commands open one.
  - In `tests/Test-Install.ps1`, a `$name` inside the block given to `Test-That` is the name of the check. Work such a value out first.
  - Kept: the skeleton's own `system/etc/fstab`, though `.core-cleanup` would write the same file after an update.
- **Order for `master`:** the skeleton first. With the new installer and the older skeleton an update puts the older table back until the skeleton is there; that install works as before item 5.
- **Not tried:** FAT32 and exFAT. Cygwin's source gives the word `ntfs` in the table no meaning.
- **Who touches `system/etc`:** `fstab` (the installer, an update, and `.core-cleanup` when it is another), `nsswitch.conf` (item 4), `bash.bashrc` (the skeleton's; it sets `PATH` itself in interactive shells), `setup/setup.rc` (`portable-init.sh`).
- **What launchers set:** the terminal, the updater and `Double Click Me` set `PATH`, `HOME`, `SHELL` and `CYGWIN`, and clear the list. `lftpsync.cmd`, `automation/1` and `2` and the help files set nothing, and ConEmu's task sets `HOME` and `PATH`.
- **What is read:** two WinSCP commands run `"${SHELL}"`, so it stays set. Nothing reads `GROUP` or `GRP`. `portable-init.sh` needs `LFTP4WIN_ROOT` and `CORE_UPDATE`.

## Item 4: what was found, and the proposals

- **Phase 3:** nothing to ask. The design settles it.
- **Found by reading, on 2026-12-31:**
  - Nothing in the skeleton's scripts reads the Windows user name, the group, `USERNAME`, `GROUP` or `GRP`. The WinSCP commands always name the server's user themselves.
  - Without a skeleton, or with one that lacks `nsswitch.conf`, Cygwin's own default gives an account home under `system\home`, and `ssh` uses that one. So the installer has to write the file.
  - `help\start - vscode.cmd` sets no `HOME`. The `passwd` file made up for that, and now `nsswitch.conf` does.
  - `WinSCP.exe` started by itself, not through `Double Click Me`, has no `HOME` either. The commands that call a bare `bash` need the launcher's `PATH`, so they should already fail there. The others, such as the quick terminal, would have got the Windows profile as home; `nsswitch.conf` now gives them the right one.
- **Tried:** Windows Terminal 1.25 passes the launcher's `HOME` on to a new tab, also in a window that was opened without it. So the `wt` choice in the WinSCP commands is safe.
- **Chosen by the owner on 2026-12-31: the smallest change.** Old `passwd` and `group` files stay, unread, and a check keeps the two copies of `nsswitch.conf` equal. `WinSCP.exe` started by itself is not covered. The tests are pushed first and seen to fail on GitHub, then the change. The findings below changed this: there is one written file in place of two copies, and that case is covered.
- **Phase 6, findings of 2027-01-01. The owner had all of them fixed the same day:**
  - **An accent in the folder's path gave the account the wrong home**, shown on GitHub: with `db_home: env`, Cygwin's first process reads `HOME` in the code page of Windows and takes it for UTF-8. So `nsswitch.conf` now holds the path itself, written at every start. This departs from design 6.1.
  - **Who writes it:** the installer, in PowerShell; then each start, in `system/.core-cleanup` of the skeleton, which the start script of an older install runs too. `portable-init.sh` has the same lines, for an install without a skeleton or with an older one. The skeleton has no `nsswitch.conf` of its own. The tests compare all three.
  - **Nothing needs `HOME` to find its home any more**, `WinSCP.exe` started by itself and VSCode included, but for a folder with a `#`. So `help\start - vscode.cmd` is as it was, and the git in VSCode keeps the user's own `.gitconfig`.
  - A folder with a `#` in its name cannot be written in that file, where a `#` always starts a comment. It gets `db_home: env`: there VSCode and a `WinSCP.exe` started by itself get the Windows profile as home, and with an accent as well the home is wrong everywhere. `portable-init.sh` has had a fault with a `#` for longer: its `sed` line for the package cache.
  - **Order for `master`:** either repository can land first. The start script does not count on the skeleton having the lines. The installer's tests do, so on `master` they fail until the skeleton's part is there.
  - After a move, the file names the old place until the first start from a launcher, as the `passwd` file did.
- **Both proposals:** the installer writes the same `nsswitch.conf` as the skeleton, after Cygwin's setup and before the first Cygwin program it starts, and gives setup the folder's `HOME`. The launchers lose their `USERNAME` line. `SHELL`, `GROUP` and `GRP` stay for item 5.
  - Smallest: old `passwd` and `group` files stay where they are, unread.
  - Most robust: a reinstall deletes them, and the older-install test also runs the new installer over the old install.

## Item 3: decisions, and what it left for later items

- **Phase 3, decided by the owner on 2026-12-31:**
  - **Form:** one file, `LFTP4WIN-installer.cmd`, that is batch and PowerShell at once. The settings stay editable at its top.
  - **The skeleton's zip:** strict HTTPS from GitHub, the newest `master` as now. A wrong or broken download stops the install. No releases and no fixed hash.
  - **The generated files:** security fixes only. They stay batch and bash and keep their names. Item 10 does the rest.
  - **Obsolete:** 32-bit, the VBScript download, the fallback from one downloader to the next, `CYGWIN_ARCH` and `CYGWIN_PATH`. An install without the skeleton stays, because the owner did not tick it.
  - **`apt-cyg`:** stays, at one fixed version checked by its hash, and is fetched only when it is missing.
  - **`home/.curlrc`:** not changed. Only the files the installer writes go around it. The backlog notes what stays open.
- **Phase 4:** three proposals were put to the owner on 2026-12-31. All of them write the file by hand, keep the pause in the batch part or poll for a key, never pass the command line into PowerShell as code, keep byte-for-byte copies of the three generated files in `tests/golden/`, and check before anything runs.
  - Smallest change: a straight port. The `set X=value` lines stay as users know them. One fast test with a stand-in for Cygwin's setup; the install test installs twice more over the first install and runs the new updater.
  - Clean structure: a function for each stage, tested one by one. The settings become `$X = 'value'`. Two fast tests; changed settings are tested by hand and on GitHub only.
  - Security first: every step of a redirect must be HTTPS, a file is locked from its check to its use, and the zip's list is read for paths that leave the folder. One fast test runs on today's installer and on the new one, a second tries hostile downloads, and the install test runs the new updater.
- **Chosen by the owner on 2026-12-31: security first, with the settings lines as users know them.**
  - **File:** a batch part with the `set X=value` lines, the choice of PowerShell by full path (`powershell.exe`, else `pwsh.exe`), and nothing of the command line passed on as code; then PowerShell, a function for each stage.
  - **Downloads:** HTTPS at every step of a redirect, TLS 1.2 or newer, a complete file, or the install stops. `file:///` is for the skeleton only, and is copied. The proxy goes to the downloads and to Cygwin's setup.
  - **Cygwin's setup:** Cygwin's own key, built into the installer. The file is held open from the check until it has run.
  - **The zip:** opens, has one top folder, and holds no path or link that leaves the install, read with the same `bsdtar` that unpacks it.
  - **Generated files:** the updater downloads with `curl -q` and checks Cygwin's setup before it runs it; `portable-init.sh` unpacks only a complete download and fetches the fixed `apt-cyg` when it is missing. The launcher does not change.
  - **Tests:** `tests/golden/` with today's three generated files; a fast test with a stand-in for Cygwin's setup, on today's installer and the new one; a fast test of hostile downloads and files; the install test also runs the new updater. No switch in the installer turns a check off.
- **Order:** the stand-in test and the golden files, passing on today's installer; the port, with the golden files unchanged; the download checks, seen to fail first; the hostile input, seen to fail first; the generated files, with their golden files changed in the same commit; documents, workflow, all gates, and one install with 5.1 made unavailable.
- **Settled while building:**
  - The updater checks Cygwin's key with the installer's own function, copied to its end and run by PowerShell. No `gpgv`: a user can leave that package out.
  - `README.md`, `LICENSE.txt`, `docs` and `.gitattributes` are left out when unpacking, not deleted afterwards.
  - `tests/Test-Features.ps1` is the test with the stand-in, `tests/Test-Download.ps1` the one with bad downloads. An early version of the first reached the real `curl` with today's installer and began a real install beside another. It was stopped, and its one registry value removed.
- **Phase 6, decided by the owner on 2026-12-31:** every finding is fixed, and certificates are still not checked for having been revoked, because that stops installs where the revocation server cannot be reached. Two reviews of the fixes followed, and what they found is fixed too. What came of it:
  - The installer looks for `--debug` in its first word only, and its batch part has no `call` before a command: a file dropped on it, or a `set.cmd` beside it, could be run.
  - The exit code of a program that fails, such as Cygwin's setup, is the installer's own.
  - Quotes around a setting are taken off. Switches written after the package list or the mirror, which the old installer passed on by accident, are not brought back.
  - This PC refuses for some seconds to run a program that was only just written, and a check that such a program did not run then passes for nothing. `Add-Planted` in `tests/Test-Features.ps1` runs each once first.
  - Two things were not tried with a real install, because the owner stopped the installs on 2026-12-31: `Test-Install.ps1` with an installer that stops half way, which must still end with a report, and with `-CoreUrl`. The gates use neither.
- All three proposed the Windows signature for Cygwin's setup. Cygwin's own key is better: it is the project's and not a person's, and it was there before.
- **Tried for the design:** asked for TLS 1.2 or newer, both PowerShells refuse the TLS 1.1 address. 5.1 follows a redirect from HTTPS to HTTP and 7 refuses it, so the installer has to look at every step. A file held open for reading only cannot be swapped and still runs. `[IO.Directory]::Delete` on a link removes the link and not what it points to. Cygwin's setup takes `--proxy host:port`.

Found in phase 2, on 2026-12-31. **Tried** means it was run, the rest was read.

- **Windows PowerShell 5.1 is on its way out.** Microsoft announced it on 2026-11-17 ([KB5137172](https://support.microsoft.com/servicing/os/windows/docs/2026/11/kb5137172-windows-powershell-5-1-deprecation)): supported now, and in Windows 11 26H2 as always; an optional feature, on by default, in the next Windows; gone in a later one, with no date. So whatever starts the installer has to take `pwsh` when `powershell.exe` is not there.
- **One file can be both** batch and PowerShell. Tried in a folder named with a space, brackets, `&`, `!` and an accent, with 5.1 and 7.7.1, exit code passed on. An updater in use fetches `LFTP4WIN-installer.cmd` alone, and `tests/Test-Install.ps1` copies that one file, so an installer in two files reaches neither whole.
- **5.1 started from PowerShell 7** inherits `PSModulePath` and cannot load `Get-AuthenticodeSignature`. Tried. Clearing the variable first is enough. The install test starts it that way.
- **Cygwin's setup** (2.941 now) checks the signature of the package list and the hash of every package itself, so a mirror need not be trusted. There are two signatures on the program itself, both tried in 5.1 and 7:
  - **Cygwin's own key**, in `setup-x86_64.exe.sig` beside it. This is the check the Cygwin FAQ describes. The RSA key `56405CF6FCC81574682A5D561A698DE9E2E56300`, made on 2020-02-27, is in `cygwin.com/key/pubring.asc`. It is good for 2.913, 2.932, 2.934, 2.936, 2.938, 2.940 and 2.941. Plain .NET verifies it with no `gpg`, and one changed bit fails.
  - **The Windows signature** of `Jon Turney`, a person's certificate until 2027-04-02. Not there on 2.932 of April 2024, there on 2.934 of May 2025.
- **GitHub does not promise the bytes** of `archive/<commit>.zip`, so a fixed hash of one can break. Release assets keep theirs, and the releases API gives a `digest` for each.
- **The dates for the fallbacks:** `curl` and `tar` are in Windows since Insider build 17063 of December 2017. VBScript is off by default from about 2027. The default execution policy on a client is `Restricted`; `-ExecutionPolicy Bypass` goes past it, but not past Group Policy.
- **Bugs of today's installer, tried:** a folder with a space in its name fails, though `README.md` says it works; a page that says "404" is taken for the skeleton's zip; a program named `curl` beside the installer is run in place of the real one; a failed download does not stop the install.
- **Bugs, read:** the proxy is never given to Cygwin's setup. `system/etc/group` and `passwd` are written relative to the current folder, which is another one when it is started as administrator. `docs`, `README.md` and `LICENSE.txt` in the folder are deleted even when they are the user's. An offline start leaves `~/bin/apt-cyg` empty.
- **An update runs a program that nothing checked.** The updater fetches Cygwin's setup with the `curl` of the install, which reads `--insecure` in `home/.curlrc`, and runs it. `curl -q` skips that file for one call. Installs in use keep the updater they have, and updates leave `home` alone.
- **`home/.curlrc` is also read** by the two notification functions in `system/etc/bash.bashrc`, which a WinSCP command calls, and by what users type. All the addresses in the skeleton are public ones with real certificates.
- **Nothing in the skeleton uses `apt-cyg`.** `README.md` offers it to users. It is fetched from another project's `master` at every start, and that project has no releases.
- **The generated files take little from the settings:** the user name (until item 4), the name of Cygwin's setup, and whether the skeleton is installed.
- **No check today** for `--debug`, the proxy, the package manager, an install without the skeleton, other settings, a failing install, a second install over the first, a start from another folder, or a folder with a space.

## What item 2 left for later items

- `tests/Test-Compat.ps1`, the `compat` gate, makes an install from the commits that were on `master` on 2026-12-31 (installer `acb97f07033fc08a404cd58c283f54fd322e9421`, skeleton `6138e2892d77f59042fbf4812b3f3425644d50bc`) and updates it twice with its own updater, the second time in a renamed folder. `tests/Common.ps1` holds what it shares with the install test. The snapshot variables and the `finally` stay at script level in each test: assigned inside a function they are lost, and the registry is then not restored.
- `portable-init.sh` and the updater of an old install report success whatever happened. Check what is there afterwards, not the exit code.
- An update obeys the exclude list that is on disk before it, so a fault in a new list shows only at the second update.
- The test names the line in each launcher that opens a window, the files that are the user's, and the files that are not installed. An item that changes one of those changes the test too.
- It checks the user name and the group since item 4. It does not update Cygwin itself.
- `tests/Test-Lock.ps1` uses a temp folder, and so a lock, of its own.
- To see the checks fail, give `-CorePath` a clone of the skeleton with breaks in it. The clone needs a Git name and address, or `git stash create` fails and the breaks are left out without a word.

## What item 1 left for later items

- `tests/Outside.ps1` holds the readers, the compare and the registry clean-up. `tests/Test-Outside.ps1`, the `outside` gate, checks it with no install, in PowerShell 7 and Windows PowerShell.
- Watched in the profile: a fixed list of names, each one level deep, and lftp's own folders under `.cache`, `.config` and `.local\share`. The desktop is read one level deep, because an install kept there takes seconds to walk and changes by itself. The Start menus are read in full.
- Cygwin setup without `--no-write-registry` writes `setup\rootdir` and `setup\x86_64\rootdir`. `cygwin1.dll` always writes one value under `Installations`, with the real path of the folder: in `HKLM` when elevated, as on the GitHub runner, else in `HKCU`.
- `tests/Test-Lock.ps1` gives a waiting run 60 seconds to end. A snapshot takes half a second. `Get-ScheduledTask` and a recursive `Get-ChildItem` took over 10.
- Since PowerShell 7.5, `[Environment]::SetEnvironmentVariable($name, $null)` leaves an empty variable. Use `Remove-Item Env:`.

## Verifications

- 2027-01-01, item 7 as finished, on GitHub. Here (`b479f38`): `install` (258 of 258), `compat` (90 of 90), `features` (124 of 124), `download` (34 of 34 in each PowerShell) and `outside` pass. Skeleton (`f31db53`): `install` and `compat` pass with the same counts. The helpers are tried with stand-ins for the programs, through a junction, a drive letter of `subst` and a network path, and without administrator rights. Most of the new checks were seen to fail first. No workflow file changed. `lock` was not run: it is in no workflow.
- 2027-01-01, item 6 as finished, on GitHub. Here (`12eeeb0`): `install` (220 of 220), `compat` (90 of 90), `features` (124 of 124), `download` (34 of 34 in each PowerShell) and `outside` pass. Skeleton (`e6c134d`): `install` and `compat` pass with the same counts. The install is made in a folder with a space, brackets, a quote and an accent in its name, moved to another such name and back, with a real Windows task. Each new check for a fault in the code failed before its fix. No workflow file changed. `lock` was not run: it is in no workflow.
- 2027-01-01, item 5 as finished, on GitHub. Here: `install` (157 of 157), `compat` (87 of 87), `features` (118 of 118), `download` (34 of 34 in each PowerShell) and `outside` pass. Skeleton: `install` and `compat` pass with the same counts. Each new check for a fault in the code failed before its fix. No workflow file changed. `lock` was not run: it is in no workflow.
- 2027-01-01, item 4 as finished, on GitHub, the first item tested there. Here (`aff69c1`): `install` (74 of 74), `compat` (80 of 80), `features` (108 of 108), `download` (34 of 34 in each PowerShell) and `outside` pass. Skeleton (`d407042`, with that installer): `install` and `compat` pass with the same counts. The install is made in a folder with a space and an accent in its name, and the older install is moved to one with an accent. Each new check for a fault in the code failed before its fix. No workflow file changed. `lock` was not run: it is in no workflow.
- 2026-12-31, item 3 as finished, each repository on its own. Here: `install` (60 of 60), `compat` (72 of 72), `features` (103 of 103), `download` (34 of 34 in each PowerShell), `lock`, `outside` and `actions` pass. Skeleton: `install`, `compat` and `actions` pass with the same counts. Each new check for a fault in the code failed before its fix. Before the review, a real install with Windows PowerShell made unavailable passed 59 of 59 on PowerShell 7.7.1, and with each of 18 protections taken out in turn a test failed. `zizmor` 1.34.0 finds nothing in either workflow, run offline. The workflows have not run on GitHub.
- 2026-12-31, item 2 as finished, each repository on its own. Here: `install` (52 of 52), `compat` (72 of 72), `lock`, `outside` and `actions` pass. Skeleton: `install`, `compat` and `actions` pass, with the same counts. On clones of the skeleton with breaks in them, under Windows PowerShell, each break makes its own checks fail and no others, a lost `PATH` and an exclude list that names too much among them. `zizmor` 1.34.0 finds nothing in either workflow. The workflows have not run on GitHub.
- 2026-12-31, item 1, each repository on its own. Before the option was added, `install` failed on `setup\rootdir`, `setup\x86_64\rootdir` and the updater check, and on nothing else. As finished, here: `install` (52 of 52), `lock`, `outside` and `actions` pass. Skeleton: `install` (52 of 52) and `actions` pass. An install through a junction also passes 52 of 52. The generated updater was read, not run.
- 2026-12-29, after the move to feature-dev: `actions` passes in both repositories. `install` and `lock` were not run again: no installer file, test or shipped skeleton file changed. `git archive` of the skeleton holds nothing under `docs/dev`.
- 2026-12-28, on the files of the tooling commit, each repository run on its own. Here: `install` (49 of 49 checks), `lock` and `actions` pass. Skeleton: `install` (49 of 49) and `actions` pass.
