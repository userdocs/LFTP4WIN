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

"The design" is `docs/dev/archive/superpowers/specs/2026-12-28-install-isolation-design.md`. The owner approved it on 2026-12-28. It is archived with the workflow that produced it, and it is still the requirement for milestone 1.

"The plan" is `docs/dev/archive/superpowers/plans/2026-12-28-install-isolation.md`. It is not followed.

## Milestone 1: the install keeps to its folder

- [ ] **1. A test that fails when an install changes anything outside its folder**
  - **Goal:** the install test records the outside before and after an install, and fails on any difference except the one registry value Cygwin always writes. The outside is: the registry under `Software\Cygwin` in both hives, the user and machine environment, scheduled tasks, shortcuts on the Desktop and Start Menu, and the watched files in the user profile. Cygwin setup stops writing `setup\rootdir`. The test removes the registry values it caused.
  - **Already decided:** design 2, 7.1 and 7.7.
  - **Repositories:** installer only.
  - **Done when:** the new check fails on the installer as it is today, then `install` passes with it.
  - **Earlier proposal:** plan task 1.
  - **Known traps:** `tests/Test-Lock.ps1` expects a waiting test to start within 60 seconds of the lock being released, so anything new runs after the lock is held and is quick. Confirm `--no-write-registry` against the live `setup-x86_64.exe`, not from memory.

- [ ] **2. A check that an older install still works**
  - **Goal:** a second test installs with the installer and skeleton that are on `master` today, updates that install to the skeleton on disk the way its own `portable-init.sh` does, and shows it still starts and still finds its home. It runs as a gate named `compat` in both repositories and in both workflows, under the same lock as the install test.
  - **Already decided:** design 8.
  - **Repositories:** both. This item is finished before any item changes what the skeleton ships.
  - **Done when:** `compat` passes in both repositories on today's skeleton.
  - **Earlier proposal:** plan task 2.
  - **Known traps:** the old installer overwrites `setup\rootdir`, so the test saves and restores it. A change under `.github/` needs the current `docs.github.com` page read first, then `tools/dev/check-actions.ps1`.

- [ ] **3. The user inside Cygwin is the Windows account**
  - **Goal:** the user and group come from Windows through `system/etc/nsswitch.conf`, and the home folder is the folder's `home`. The installer and `portable-init.sh` no longer write `passwd` or `group`. The `LFTP4WIN_USERNAME` setting is gone.
  - **Already decided:** design 6.1, where the owner chose option A, and 7.4.
  - **Repositories:** both.
  - **Done when:** `install` and `compat` pass, with checks that there is no `passwd` or `group` file, that the user inside is the Windows account, and that an older install keeps its home.
  - **Earlier proposal:** plan task 3.
  - **Known traps:** measured on 2026-12-28: with `db_home: env` and `HOME` not set, home becomes the Windows profile. Every launcher must set `HOME`. `db_home: /home` gives the wrong folder on an older install's mount table.
  - **The WinSCP layer:** the user name changes, so phase 2 finds every place the layer reads it or the home folder. A search on 2026-12-30 found such reads in `winscp_lftpsync_setup.WinSCPextension.sh` and `system/scripts/functions.sh`; they were not read through.

- [ ] **4. One start-up file**
  - **Goal:** one file in the skeleton sets the environment and writes the mount table: two lines, root mounted `noacl`, rewritten at every start so that a moved folder works. Every batch file that starts a program from `system\` calls it. The installer's generated launcher and updater call it too, and fall back to setting `PATH` and `HOME` when it is missing. The installer's own Cygwin calls use the same environment. Symlinks are made in the form that survives a copy (`CYGWIN=winsymlinks:sys`). Variables set outside (`HOME`, `CYGWIN`, `XDG_*`, `LFTP_HOME`, `CURL_HOME`, `BASH_ENV`, `ENV`, a `PATH` entry) do not steer it.
  - **Already decided:** design 6.2, 6.4, 7.2, 7.3 and 7.6.
  - **Repositories:** both.
  - **Done when:** `install` and `compat` pass, with checks for the mount, the environment inside, every entry point calling the file, a second start while one is running, and a start with nothing set outside, as Task Scheduler does.
  - **Earlier proposal:** plan tasks 4 and 5.
  - **Known traps:**
    - A root line that names the old place must be gone before any Cygwin program runs in a moved folder: with a stale line, `/etc` and `/tmp` are not found.
    - A path in the mount table needs `\040` for a space and UTF-8 for an accent. Written from `cmd`, it depends on the console's code page.
    - Windows `curl` reads `%HOME%\.curlrc`, and the skeleton's `home\.curlrc` holds `--insecure`. In the installer, `HOME` is set after its downloads.
    - With `PATH` holding only Cygwin's `bin`, a bare `timeout` in the updater runs Cygwin's.
    - `winscp_terminal.WinSCPextension.sh` and `winscp_terminal_quick.WinSCPextension.sh` run `"${SHELL}"`.
    - **The WinSCP layer:** one entry point, `system/scripts/lftpsync.cmd`, is in the layer, so making it call the start-up file needs the owner's yes in phase 3. No extension is edited. The environment the extensions get from WinSCP must hold what it holds today.
    - `ConEmu.xml` is left out of updates, so its own `HOME` and `PATH` lines stay as they are on installs in use.

- [ ] **5. Permissions, and moving the folder**
  - **Goal:** after the first start, nothing in the install has permissions of its own: they are reset to inherit once Cygwin setup has run, and not again at every start. The folder can be renamed or moved, including to a name with a space, brackets and an accent, and still works. `help/troubleshooting - ownership.cmd` works on a folder with a space in its name.
  - **Already decided:** design 2, 6.2 and 7.5.
  - **Repositories:** both.
  - **Done when:** `install` and `compat` pass, with checks that no item has its own permissions, that the reset runs once, and that lftp, home and root are right after a rename.
  - **Earlier proposal:** plan task 6.
  - **Known traps:** installs in use run `system/.core-cleanup` at every start with their old mount table, so it cannot assume `noacl`. Measured: the reset takes about six seconds on a fresh install.

- [ ] **6. Removing what an install leaves outside**
  - **Goal:** a helper in `help` removes the registry value and the `lftpsync` scheduled task that belong to this folder, and no other install's. `help/remove usb.cmd` closes only programs that run from this folder. The WinSCP extension finds `schtasks` without a fixed `C:` drive.
  - **Already decided:** design 6.3, 7.8 and 7.9.
  - **Repositories:** both.
  - **Done when:** `install` and `compat` pass, with checks that this folder's programs are stopped, that a program from a folder beside it is left running, and that no registry value names this folder afterwards.
  - **Earlier proposal:** plan task 7.
  - **Known traps:** two installs side by side whose names start the same, such as `LFTP4WIN` and `LFTP4WIN2`. Today `remove usb.cmd` stops eight programs by name across the whole PC: never run it to probe.
  - **The WinSCP layer:** finding `schtasks` without a fixed `C:` drive is an edit to `winscp_lftpsync_setup.WinSCPextension.sh`. Design 7.9 approved it on 2026-12-28, before the owner's rule of 2026-12-30, so phase 3 asks again. Without a yes, that part is left out.

- [ ] **7. Documentation, and closing the milestone**
  - **Goal:** `README.md` says what LFTP4WIN changes on a PC and how to undo it. Both `AGENTS.md` files carry the rules the milestone introduced. The skeleton's `help/readme.md` describes the removal helper. Phase 6 reviews both branches whole, from the commit that added this backlog.
  - **Already decided:** design 7.8 for the README, and 9 for the manual check, which is the owner's to run.
  - **Repositories:** both.
  - **Done when:** every gate passes in both repositories, and the owner has the list for the manual check.
  - **Earlier proposal:** plan task 8.

Not covered by milestone 1: installing straight into a folder with a space in its name. The test's own notes say to avoid it.

## Milestone 2: after isolation

An outline only. The owner has not approved any of it, so each item starts at phase 1 with nothing decided.

- [ ] **8. The updater takes the skeleton from a chosen source.** The installer already can, through `LFTP4WIN_CORE_URL`.
- [ ] **9. The terminal launcher, the updater and `portable-init.sh` become real files in the skeleton,** so that an update refreshes them.
- [ ] **10. One Cygwin package list,** kept in the skeleton and read by both install and update.
- [ ] **11. The installer is trimmed** to: fetch Cygwin setup, run it, unpack the skeleton, hand over.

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
    - Counted on 2026-12-29: 187 of the skeleton's 610 tracked files are under `system/applications/conemu`, about 27 MB, and 34 other skeleton files name ConEmu. In the installer: lines 51 and 506 to 512 of `LFTP4WIN-installer.cmd`, `README.md`, and `tests/Test-Install.ps1` line 238, which expects `ConEmu64.exe` to be there.
    - The scheduled task that `winscp_lftpsync_setup.WinSCPextension.sh` creates runs `system/scripts/lftpsync.cmd`, which starts ConEmu. A task made by an install in use keeps pointing at that file, so the file keeps its name and place.
    - Eleven WinSCP extensions have a `TERMINAL` option whose value is used in their `@command` line. In four it is a checkbox with only ConEmu as the other choice, so the option cannot simply go. `winscp_iperf3.WinSCPextension.sh` also has a branch of its own for ConEmu.
    - `system/scripts/functions.sh` clears sockets from `/tmp` when no `conemu-cyg-64` process is left. Without ConEmu that test is always true.
    - `system/.core-cleanup` already names two old ConEmu files, and `system/.core-update-excludes` names `ConEmu.xml`.
    - `Double Click Me - WinSCP Startup.cmd` writes a comment naming `LFTP4WIN-conemu.cmd` into `fstab` at every start, and `system/etc/fstab` holds the same comment.
    - The docsify site in `docs/` and the readme files in `automation`, `downloads`, `help`, `home` and `keys` describe ConEmu as the terminal.
    - Never run `system/scripts/lftpsync.sh` or `help/remove usb.cmd` to probe.
  - **What it changes for other items:** item 4 has three fewer entry points to change and loses its `ConEmu.xml` trap on new installs. Item 6 has one fewer program for `help/remove usb.cmd` to close. The manual check in design 9 has one fewer program.

## Loose ends

Found while reading the code on 2026-12-28. None is an item yet. Fold one into the item that touches the same code, or the owner makes it an item.

- The installer, and the `portable-init.sh` it writes, have the skeleton's `master.zip` URL fixed in them. Only the installer's copy can be overridden so far. Item 8 covers it.
- The updater downloads a new `LFTP4WIN-installer.cmd` but never runs it, so the three generated files stay as they were at install time. Item 9 covers it.
- The package list is in two places and differs: the skeleton's `system/.core-update-requirements` has `gnupg2`, `unzip`, `libjansson-devel`, `libjansson4` and `libiconv`, which the installer's `CYGWIN_PACKAGES` lacks. Item 10 covers it.
- The start-up block (`fstab`, `portable-init.sh`, `kageant`) is written by the installer and repeated in the skeleton's `Double Click Me - WinSCP Startup.cmd`. Item 4 covers it.
- `system/.core-update-excludes` names every path under `LFTP4WIN-CORE-master/`, so it only fits the `master` zip.
- `:download_with_vbs` uses `%INSTALL_ROOT%`, which is never set.
- The 32-bit branch may be dead: check at cygwin.com whether 32-bit Cygwin is still published before removing it.
- `README.md` names a different mirror from the installer, and says the terminal is ConEmu when the default is mintty. The ConEmu part belongs to the item under "Set aside by the owner".
- The update path (`LFTP4WIN-updater.cmd`, and `CORE_UPDATE` in `portable-init.sh`) has no test. Item 2 covers part of it.
- Found on 2026-12-29 by reading, not run: `system/.core-cleanup` removes `../docs`, `../README.md`, `../LICENSE.txt` and `../.gitattributes` relative to the working directory. Cygwin's `/etc/profile` changes to `$HOME` first, unless `CHERE_INVOKING` is set outside. With it set, those paths are beside wherever the launcher was started. `CHERE_INVOKING` is not in the design's list of outside variables. Item 4 covers it.

## The owner's steps

These need no run of feature-dev, and no agent does them unasked.

- **Pushing.** Nothing is pushed. `pre-push` refuses until the owner runs `git config userdocs.allowPush true` in each repository. Design 10 gives the order: the installer's first four commits reach `master` before the skeleton's, because the skeleton's workflow needs `tests/Test-Install.ps1` on the installer branch it pairs with.
- **After the first push:** watch the workflows run on GitHub for the first time, then download the skeleton's branch zip and confirm that `export-ignore` leaves the same files out as `git archive` does.
- **Registry values left by test installs** on the development PC: say whether they are to be removed. Item 1 makes the test clean up after itself.
- **The manual check** in design 9, once milestone 1 is built.
