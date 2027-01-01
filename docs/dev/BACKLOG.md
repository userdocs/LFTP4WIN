# Backlog

The work left to do in `LFTP4WIN` (here) and `../LFTP4WIN-CORE`, as items for the `feature-dev` plugin. One item is one run of `/feature-dev:feature-dev`, through all seven phases. Items run in this order, one at a time.

**No item starts until the owner says so.** The owner said this on 2026-12-29.

How a run goes in these repositories is in `CLAUDE.md`. The state of the item in hand is in `STATUS.md`.

## Scope of this stage

The owner set this on 2026-12-30. The work is the installer, how it unpacks the skeleton, and the Cygwin environment an install ends with.

**The WinSCP layer is not changed.** The skeleton's WinSCP custom commands and the scripts they run drive lftp and the ssh tools for the user, and they must keep working as they do today. The files, and the rule in full, are in the skeleton's `AGENTS.md`. For every item:

- No file of the layer is edited unless the owner agrees to that change by name. Phase 3 asks. Where an item below was written before this rule and names such a change, it says so, and the earlier approval of the design does not count as that yes.
- Before an item changes the environment, phase 2 finds what the layer reads from it: variables, paths, mount points, the user name and the home folder. What cannot be understood is left alone.
- **Done when**, added to every item: `git diff master -- system/applications/winscp system/scripts home/extensions` in the skeleton shows only the changes the owner agreed to.

## How to read an item

- **Goal:** what is true when the item is done.
- **Already decided:** the sections of the approved design that settle it. Phases 1 and 3 do not ask the owner these again.
- **Repositories:** which are changed. Where both are, the skeleton is committed first.
- **Done when:** what the gates must show.
- **Earlier proposal:** the task of the archived plan that covered the same ground. Give it to phase 4 as one proposal beside the architects' own. It was never built, so nothing in it is proven.
- **Known traps:** things measured or found on 2026-12-28 that a design must allow for.

"The design" is `docs/dev/archive/superpowers/specs/2026-12-28-install-isolation-design.md`. The owner approved it on 2026-12-28. It is archived with the workflow that produced it, and it says why milestone 1 was made. Item 3 is not in it: the owner added that on 2026-12-30. `docs/dev/archive/milestone-1.md` says where items 4 to 7 left the design, and holds.

"The plan" is `docs/dev/archive/superpowers/plans/2026-12-28-install-isolation.md`. It is not followed.

## Milestone 1: the install keeps to its folder

- [x] **1. A test that fails when an install changes anything outside its folder**
  - **Goal:** the install test records the outside before and after an install, and fails on any difference except the one registry value Cygwin always writes. The outside is: the registry under `Software\Cygwin` in both hives, the user and machine environment, scheduled tasks, shortcuts on the Desktop and Start Menu, and the watched files in the user profile. Cygwin setup stops writing `setup\rootdir`. The test removes the registry values it caused.
  - **Already decided:** design 2, 7.1 and 7.7.
  - **Repositories:** installer only.
  - **Done when:** the new check fails on the installer as it is today, then `install` passes with it.
  - **Earlier proposal:** plan task 1.
  - **Known traps:** `tests/Test-Lock.ps1` expects a waiting test to start within 60 seconds of the lock being released, so anything new runs after the lock is held and is quick. Confirm `--no-write-registry` against the live `setup-x86_64.exe`, not from memory.

- [x] **2. A check that an older install still works**
  - **Goal:** a second test installs with the installer and skeleton that are on `master` today, updates that install to the skeleton on disk the way its own `portable-init.sh` does, and shows it still starts and still finds its home. It runs as a gate named `compat` in both repositories and in both workflows, under the same lock as the install test.
  - **Already decided:** design 8.
  - **Repositories:** both. This item is finished before any item changes what the skeleton ships.
  - **Done when:** `compat` passes in both repositories on today's skeleton.
  - **Earlier proposal:** plan task 2.
  - **Known traps:** the old installer overwrites `setup\rootdir` and `setup\x86_64\rootdir`, so the test saves and restores both. `Restore-OutsideRegistry` in `tests/Outside.ps1` does that. A change under `.github/` needs the current `docs.github.com` page read first, then `tools/dev/check-actions.ps1`.

- [x] **3. The installer in current PowerShell**
  - **Goal:** the installer's work is done by PowerShell written to today's practice, in place of batch. It still installs unattended. A user can still start it by double-clicking, with no administrator rights. It keeps every feature it has today, except those the owner agrees are obsolete. Everything it downloads is checked before it is used or run.
  - **Already decided:** the owner asked for this on 2026-12-30, in these words: "i want the lftp4win installer script brought inline with powershell 2026, it need to remain able to install unattended and not lose any existing features, unless they are obselete, like x86 support. security is paramount." So 32-bit support goes. The owner also chose, on 2026-12-30, which PowerShell runs it: the one built into Windows. The code is written to today's practice and runs on Windows PowerShell 5.1 and on PowerShell 7, so a user installs nothing first. Nothing else is decided, and the design does not cover it. Phase 3 asks:
    - **What the user double-clicks.** Windows opens a `.ps1` in an editor and, by default, refuses to run scripts. So either a small `LFTP4WIN-installer.cmd` stays as the thing that starts PowerShell, or the way a user starts an install changes.
    - **What "security is paramount" covers.** The candidates are under "Known traps". Some change what a user sees, so each is the owner's to accept.
    - **Which features are obsolete**, from the full list that phase 2 makes. Named so far: 32-bit, by the owner. Candidates: the VBScript download, and settings that nothing reads.
    - **Whether the three generated files change with it.** The updater is batch that the installer writes out a line at a time. Suggested to the owner on 2026-12-30, when asked how to handle it: ship it as a real PowerShell file in the skeleton, which is item 10, and have it check what it downloads. Not decided.
  - **Repositories:** the installer. The skeleton only if the owner agrees to ship the updater from it.
  - **Done when:** before anything is rewritten, the install test has a check for each feature that is kept, and they pass on today's installer. Then `install`, `outside`, `compat` and `lock` pass on the new one, and the install is shown to work when started under Windows PowerShell 5.1 and under PowerShell 7. An unattended run needs no key press. A download that fails its check stops the install, and nothing from it is run.
  - **Earlier proposal:** none. Items 10 and 12 cover nearby ground: phase 4 says what is done here and what is left to them.
  - **Known traps:**
    - Looked up on 2026-12-30: the newest PowerShell is 7.7.1, of 2026-12-08, and 7.6 is still getting releases. This PC has both 7.7.1 and Windows PowerShell 5.1.
    - An install in use downloads `LFTP4WIN-installer.cmd` from `master` by that name when it updates its core files, and never runs it. A file of that name has to stay on `master`.
    - `tests/Test-Install.ps1` copies and runs `.\LFTP4WIN-installer.cmd`, `tests/Test-Lock.ps1` makes a stand-in with that name, and `README.md` tells users to run it.
    - Features read from the installer on 2026-12-30, not a complete list: the settings at its top (`PROXY_HOST`, `PROXY_PORT`, `LFTP4WIN_USERNAME`, `CYGWIN_PACKET_MANAGER`, `CYGWIN_PACKAGES`, `INSTALL_LFTP4WIN_CORE`, `CYGWIN_MIRROR`, `CYGWIN_ARCH`, `CYGWIN_PATH`, `DELETE_CYGWIN_PACKAGE_CACHE`); `--debug`; `LFTP4WIN_UNATTENDED`; `LFTP4WIN_CORE_URL`, which also takes a `file:///` archive; three ways to download, tried in turn; writing `fstab`, `passwd` and `group`; unpacking the skeleton; writing the updater, the terminal launcher and `portable-init.sh`; removing `docs`; a 60-second pause at the end.
    - Security, as the installer is today:
      - Cygwin's setup program is downloaded and run with no check of who signed it. The skeleton's zip is used with no check either.
      - The PowerShell download allows TLS 1.0 and 1.1 (label `:download_with_powershell`).
      - The third download method writes and runs a VBScript file. It also uses a variable that is never set, so the file lands in the current folder.
      - `portable-init.sh` downloads `apt-cyg` from another project's `master` branch into `~/bin`, with no check.
      - The skeleton's `home/.curlrc` holds `--insecure`, so no `curl` inside an install checks a certificate. That includes the download of `apt-cyg` and, on update, of the skeleton.
      - The generated updater fetches the installer and the package list from `master` over the network, with no check.
    - The scope rule applies. `home/.curlrc`, and `system/etc/lftp.conf` with its `ssl:verify-certificate false`, are settings the WinSCP layer may depend on. Find out before changing either, and ask the owner.
    - To confirm at the source in phase 2, not from memory: since which Windows version `curl.exe` and `tar.exe` are built in; Microsoft's dates for retiring VBScript; the default execution policy.
    - Found on 2026-12-31: Cygwin's setup program carries an Authenticode signature that Windows reports as valid. The signer is `CN=Jon Turney`, and the certificate runs out on 2027-04-02, so a check must not pin that one certificate.
    - `AGENTS.md` section 1 calls the installer "one Windows batch file", and its installer rules describe the `echo` lines. Both change with this item.

- [x] **4. The user inside Cygwin is the Windows account**
  - **Goal:** the user and group come from Windows through `system/etc/nsswitch.conf`, and the home folder is the folder's `home`. The installer and `portable-init.sh` no longer write `passwd` or `group`. The `LFTP4WIN_USERNAME` setting is gone.
  - **Already decided:** design 6.1, where the owner chose option A, and 7.4.
  - **Repositories:** both.
  - **Done when:** `install` and `compat` pass, with checks that there is no `passwd` or `group` file, that the user inside is the Windows account, and that an older install keeps its home.
  - **Earlier proposal:** plan task 3.
  - **Known traps:** measured on 2026-12-28: with `db_home: env` and `HOME` not set, home becomes the Windows profile. Since the path itself is written, only what runs `portable-init.sh` must set `HOME`, because that value is what gets written. `db_home: /home` gives the wrong folder on an older install's mount table. Found on 2027-01-01: `db_home: env` gives the wrong home when the path has an accent, so the path itself is written at every start. `docs/dev/archive/milestone-1.md` has the details.
  - **The WinSCP layer:** the user name changes, so phase 2 finds every place the layer reads it or the home folder. A search on 2026-12-30 found such reads in `winscp_lftpsync_setup.WinSCPextension.sh` and `system/scripts/functions.sh`; they were not read through.

- [x] **5. The environment of an install**
  - **Goal:** the Cygwin environment is complete when the installer ends. The installer writes the whole mount table once, naming no folder, and the skeleton ships the same file; `system/.core-cleanup` puts it right in installs whose older launcher writes one of its own. The launchers, the installer and `system/etc/bash.bashrc` see to it that variables set outside (`HOME`, `CYGWIN`, `XDG_*`, `LFTP_HOME`, `CURL_HOME`, `BASH_ENV`, `ENV`, a `PATH` entry) do not steer the programs, and symlinks are made in the form that survives a copy (`CYGWIN=winsymlinks:sys`).
  - **Already decided:** the owner chose on 2027-01-01 to streamline what is there, with no new file. That replaces design 6.4, 7.2 and 7.3, which asked for one start-up file that every batch file calls and that rewrites the table. Design 6.2 and 7.6 stand, but for `/tmp`, which keeps permissions of its own.
  - **Repositories:** both.
  - **Done when:** `install` and `compat` pass, with checks for the mounts, the environment that each launcher and the scheduled sync end with, a second start while one is running, and a start with nothing set outside, as Task Scheduler does.
  - **Earlier proposal:** plan tasks 4 and 5, not followed.
  - **Left as it is:** `system/scripts/lftpsync.cmd` and `help\start - vscode.cmd`. ConEmu itself and VSCode still see what is set in Windows; the shells in them do not.
  - **Known traps**, for later items too:
    - `system/.core-cleanup` writes `nsswitch.conf` with the home folder in it at every start, since item 4. `portable-init.sh` has the same lines, for installs without the skeleton or with an older one, and the installer writes the file once in PowerShell. Keep them equal.
    - Windows `curl` reads `%HOME%\.curlrc`, and the skeleton's `home\.curlrc` holds `--insecure`. The installer uses no `curl`. The files it writes call Cygwin's with `-q`, which skips that file.
    - With `PATH` holding only Cygwin's `bin`, a bare `timeout` runs Cygwin's. The updaters in use have one. The one written since item 3 names Windows' own by its full path.

- [x] **6. Permissions, and moving the folder**
  - **Goal:** after the first start, nothing in the install has permissions of its own: they are reset to inherit once Cygwin setup has run, and not again at every start. The folder can be renamed or moved, including to a name with a space, brackets and an accent, and still works. `help/troubleshooting - ownership.cmd` works on a folder with a space in its name.
  - **Already decided:** design 2, 6.2 and 7.5.
  - **Repositories:** both.
  - **Done when:** `install` and `compat` pass, with checks that no item has its own permissions, that the reset runs once, and that lftp, home and root are right after a rename.
  - **Earlier proposal:** plan task 6, not followed.
  - **Added by the owner:** the first start after a move also puts the Windows task and the download folder of `lftpsync` right.
  - **Known traps, for later items too:** installs in use run `system/.core-cleanup` at every start with their old mount table, so it cannot assume `noacl`. `/tmp` is mounted with permissions of its own since item 5, because programs such as tmux need to lock others out there: leave `system/tmp` out of the reset and of the check. A `mkdir -m 700` fails on a `noacl` mount, a `chmod` does not. Measured: the reset takes about six seconds on a fresh install. `tests/Test-Compat.ps1` always tells the old updater not to update Cygwin, though its default is to do so, so it does not show what a Cygwin update does to the permissions of an install in use.

- [x] **7. Removing what an install leaves outside**
  - **Goal:** `help/remove usb.cmd` closes only the programs of this folder and removes its registry values. `help/remove from this pc.cmd` does the same and deletes the `lftpsync` scheduled task when it is this folder's. Neither touches another install. The WinSCP extension finds `schtasks` without a fixed `C:` drive, and can make a task for ONLOGON.
  - **Already decided:** design 6.3, 7.8 and 7.9. The owner changed 7.8 on 2027-01-01: unplugging keeps the task.
  - **Repositories:** both.
  - **Done when:** `install` and `compat` pass, with checks that this folder's programs are stopped, that a program from a folder beside it is left running, and that no registry value names this folder afterwards.
  - **Earlier proposal:** plan task 7, not followed.
  - **Known traps:** two installs side by side whose names start the same, such as `LFTP4WIN` and `LFTP4WIN2`. Never run either helper to probe an install: they close its programs and remove its traces.
  - **The WinSCP layer:** finding `schtasks` without a fixed `C:` drive is an edit to `winscp_lftpsync_setup.WinSCPextension.sh`. Design 7.9 approved it on 2026-12-28, before the owner's rule of 2026-12-30, so phase 3 asked again. The owner agreed on 2027-01-01, to that and to ONLOGON.
  - **Left as it is:** all installs share the one task name, so "lftpsync setup" takes over the task of another install, and its reset and `automation/5` delete it. Programs kept outside `system`, such as in `downloads`, are not closed. Values and tasks of an earlier place stay.

- [x] **8. Documentation, and closing the milestone**
  - **Goal:** `README.md` says what LFTP4WIN changes on a PC and how to undo it. Both `AGENTS.md` files carry the rules the milestone introduced. The README names the two helpers of item 7 and what stays after a move. Phase 6 reviews both branches whole, from the commit that added this backlog.
  - **Already decided:** design 7.8 for the README, and 9 for the manual check, which is the owner's to run.
  - **Repositories:** both.
  - **Done when:** every gate passes in both repositories, and the owner has the list for the manual check.
  - **Earlier proposal:** plan task 8, not followed.

## Milestone 2: after isolation

An outline only. The owner has not approved any of it, so each item starts at phase 1 with nothing decided.

- [ ] **9. The updater takes the skeleton from a chosen source.** The installer already can, through `LFTP4WIN_CORE_URL`.
- [ ] **10. The terminal launcher, the updater and `portable-init.sh` become real files in the skeleton,** so that an update refreshes them.
- [ ] **11. One Cygwin package list,** kept in the skeleton and read by both install and update.
- [ ] **12. The installer is trimmed** to: fetch Cygwin setup, run it, unpack the skeleton, hand over.

## Set aside by the owner

Not in the order above, and no agent starts it. The owner said on 2026-12-30: "lets skip conemu for now. i'll handle iot later". It is kept here so that what was found is not lost.

- **ConEmu is gone**
  - **Goal:** the skeleton no longer ships ConEmu, nothing starts it, and no file in either repository names it, apart from the exceptions the owner agrees to in phase 3. Whatever ran in ConEmu runs in something an install already has: the scheduled `lftpsync` task, the two `lftpsync` testers in `automation`, and the terminal choice in the WinSCP extensions and in the generated `LFTP4WIN-terminal.cmd`.
  - **Already decided:** the owner asked for this on 2026-12-29, in these words: "purge all references to conemu". Nothing else is decided, and the design does not cover it. Phase 3 asks:
    - What runs `lftpsync.sh` in place of ConEmu, for the scheduled task (which starts minimised today) and for the two testers.
    - Whether an install in use has its `system/applications/conemu` folder deleted at its next update. An update never deletes a file: only `system/.core-cleanup` does, and to delete the folder it has to name it. So either that one line stays as a reference, or installs in use keep an unused ConEmu.
    - What happens to a user who chose ConEmu: in a WinSCP extension's options, which are saved in their own `WinSCP.ini`, or with `set TERMINAL=conemu` in their `LFTP4WIN-terminal.cmd`. Updates replace neither file.
    - Whether the archive in `docs/dev/archive/superpowers/` is edited. It is a record of what was written at the time.
    - Git history is not rewritten: ConEmu's files stay in the history of `master`, which is published. Say so if that is not what was meant.
    - **The WinSCP layer.** Eleven WinSCP extensions, `system/scripts/functions.sh`, `system/scripts/lftpsync.cmd` and `system/scripts/lftpsync.sh` name ConEmu, and all are in the layer the owner said on 2026-12-30 not to change. Phase 3 asks whether they are changed for this item. If `lftpsync.cmd` is not changed, ConEmu itself has to stay, because the scheduled task runs in it; the item then removes only what nothing in the layer uses.
  - **Repositories:** both. It changes what the skeleton ships, so it comes after item 2 whenever it runs.
  - **Done when:** the install test fails on the skeleton as it is today, because it finds ConEmu; then `install` and `compat` pass, with checks that `system\applications\conemu` is not in a new install, that no shipped file names ConEmu, and that an older install still starts its terminal after it updates. `git grep -i conemu` in both branches finds only the agreed exceptions.
  - **Earlier proposal:** none.
  - **Known traps:**
    - Counted on 2026-12-29: 187 of the skeleton's 610 tracked files are under `system/applications/conemu`, about 27 MB, and 34 other skeleton files name ConEmu. In the installer: the comment above `INSTALL_LFTP4WIN_CORE` and the text of the terminal launcher in `LFTP4WIN-installer.cmd`, its copy in `tests/golden`, `README.md`, and the skeleton checks in `tests/Test-Install.ps1`, which expect `ConEmu64.exe` to be there.
    - The scheduled task that `winscp_lftpsync_setup.WinSCPextension.sh` creates runs `system/scripts/lftpsync.cmd`, which starts ConEmu. A task made by an install in use keeps pointing at that file, so the file keeps its name and place.
    - Eleven WinSCP extensions have a `TERMINAL` option whose value is used in their `@command` line. In four it is a checkbox with only ConEmu as the other choice, so the option cannot simply go. `winscp_iperf3.WinSCPextension.sh` also has a branch of its own for ConEmu.
    - `system/scripts/functions.sh` clears sockets from `/tmp` when no `conemu-cyg-64` process is left. Without ConEmu that test is always true.
    - `system/.core-cleanup` already names two old ConEmu files, and `system/.core-update-excludes` names `ConEmu.xml`.
    - Until item 5, `fstab` had a comment naming `LFTP4WIN-conemu.cmd`.
    - The docsify site in `docs/` and the readme files in `automation`, `downloads`, `help`, `home` and `keys` describe ConEmu as the terminal.
    - Never run `system/scripts/lftpsync.sh` or `help/remove usb.cmd` to probe.
  - **What it changes for other items:** item 7 has one fewer program for `help/remove usb.cmd` to close. The manual check in design 9 has one fewer program.

## Loose ends

Found while reading the code on 2026-12-28. None is an item yet. Fold one into the item that touches the same code, or the owner makes it an item.

- The installer, and the `portable-init.sh` it writes, have the skeleton's `master.zip` URL fixed in them. Only the installer's copy can be overridden so far. Item 9 covers it.
- The updater downloads a new `LFTP4WIN-installer.cmd` but never runs it, so the three generated files stay as they were at install time. Item 10 covers it.
- The package list is in two places and differs: the skeleton's `system/.core-update-requirements` has `gnupg2`, `unzip`, `libjansson-devel`, `libjansson4` and `libiconv`, which the installer's `CYGWIN_PACKAGES` lacks. Item 11 covers it.
- The start-up block (the environment, `portable-init.sh`, `kageant`) is written by the installer and repeated in the skeleton's `Double Click Me - WinSCP Startup.cmd`. The install test compares the list of variables in them. Item 10 covers the rest.
- Other users of the PC who can read the install folder can read the socket of `ssh-pageant` in `system\tmp` while a shell is open. Shown on 2027-01-01, also with the mount table from before item 5. `README.md` tells users to choose a private folder; nothing closes it.
- An install from before item 1 has its folder in the registry. Cygwin's setup, started by hand without `--root`, finds the folder there, reads its `fstab` and should then offer `\` (found by reading, 2027-01-01). Nothing of ours starts it that way. The helpers of item 7 remove the value.
- `apt-cyg` does not work in a fresh install: `libiconv` is not in `CYGWIN_PACKAGES`. An update of Cygwin adds it, and `README.md` says so. Item 11 covers it.
- `system/.core-update-excludes` names every path under `LFTP4WIN-CORE-master/`, so it only fits the `master` zip.
- `README.md` says the terminal is ConEmu when the default is mintty. That belongs to the item under "Set aside by the owner".
- `tests/Test-Compat.ps1` tests the update of the skeleton with the updater of an old install. It does not update Cygwin itself. `tests/Test-Install.ps1` does, with the updater of the installer under test.
- `home/.curlrc` holds `--insecure`. The owner decided on 2026-12-31, for item 3, to leave the file as it is: two notification functions that a WinSCP command calls read it. So these stay open: any other `curl` in an install checks no certificate, and the updater of an install made before item 3 downloads Cygwin's setup that way and runs it.
- A comment in the skeleton's `system/scripts/lftpsync-config.sh` says that `0` takes the value of `lftp.conf`. For `lftpsync.sh` it does not: only an empty value does. The file is in the WinSCP layer, so it was left.
- A copy of an install carries `system/.install-place` along. Started before the original, after that one was moved, it takes over the original's `lftpsync` task. The start says so; nothing tells the two apart.
- A file that is taken out of the skeleton or renamed stays in installs in use unless `system/.core-cleanup` removes it. No test notices a forgotten line there: `tests/Test-Compat.ps1` checks that what the skeleton has arrives, not that what it no longer has is gone.
- The updater does not work in a folder with `!` in its name: it is batch with delayed expansion. Updaters written before item 6 stop at a `)` too, and they are never replaced. It also says it succeeded when `portable-init.sh` could not download. Item 10 covers both.
- The terminal launcher does not work in a folder with `&` in its name, and neither does the skeleton's `Double Click Me - WinSCP Startup.cmd`: both write `set NAME=%~dp0...` without quotes. The installer itself does work there. Design 2 leaves such names out.
- With `TERMINAL` set to `wt`, the terminal launcher starts `wt` by its bare name, so a `wt.exe` beside the launcher would run in its place. Item 10 covers it.
- An `apt-cyg` that an older install fetched, unchecked, stays as it is after a new install over it.
- `system/.core-cleanup` deletes `docs`, `README.md`, `LICENSE.txt` and `.gitattributes` in the install folder also when they are the user's own, at every start. Since item 3 the installer no longer unpacks them, so the four lines are needed only for updates: the updater, new or old, still unpacks them.

## The owner's steps

These need no run of feature-dev, and no agent does them unasked.

- **Pushing to `master`.** `modernise` is pushed in both repositories since 2027-01-01, `master` is not. Two pushes, the second right after the first, because users get both files from `master`:
  1. In `LFTP4WIN-CORE`: `git push origin modernise:master`. This comes first: it brings the fix that stops a start from deleting files outside the install, and the installer that is live today works with the new skeleton.
  2. In `LFTP4WIN`: `git push origin modernise:master`.
  3. Read the run of `master` in both. The skeleton's fails when it starts before the second push, because the tests come from the installer's `master`: then `gh run rerun <id> --failed -R userdocs/LFTP4WIN-CORE`.

  This replaces the three steps of design 10. They were there for the tests only, and the step in between fails its own older-install test. Tried on GitHub on 2027-01-01:
  - The live installer with the new skeleton: `install` of item 2 passes (52 of 52). That installer differs from the live one only in settings for tests and in `--no-write-registry`.
  - The new installer with the live skeleton: it installs, starts, updates and survives a move. What fails is what the old skeleton does not have.
  - An install of today, updated with its own updater: `compat`.
  - The new installer over an install of today: `compat`, its last stage.

  Nobody tried to go back to the old skeleton after an update to the new one. The push also publishes the skeleton's `docs/` as the site, `docs/dev` included, though no page links to it.
- **The check by hand** (design 9), once, in a user account on Windows that has never had LFTP4WIN. It shows what the included programs leave in the registry, which no test sees.
  1. In `regedit`, export `HKEY_CURRENT_USER\Software` to `before.reg`.
  2. Install LFTP4WIN. Start `Double Click Me - WinSCP Startup.cmd`, and open a server. From WinSCP open the terminal, KiTTY and Notepad++. Close everything.
  3. Run `help\remove from this pc.cmd`.
  4. Export the same key to `after.reg` and compare the two files. Any new key of Cygwin, KiTTY, PuTTY, WinSCP, ConEmu or Notepad++ is a finding.
