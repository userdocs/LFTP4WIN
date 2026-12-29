# Backlog

The work left to do in `LFTP4WIN` (here) and `../LFTP4WIN-CORE`, as items for the `feature-dev` plugin. One item is one run of `/feature-dev:feature-dev`, through all seven phases. Items run in this order, one at a time.

**No item starts until the owner says so.** The owner said this on 2026-12-29.

How a run goes in these repositories is in `CLAUDE.md`. The state of the item in hand is in `STATUS.md`.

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

## Loose ends

Found while reading the code on 2026-12-28. None is an item yet. Fold one into the item that touches the same code, or the owner makes it an item.

- The installer, and the `portable-init.sh` it writes, have the skeleton's `master.zip` URL fixed in them. Only the installer's copy can be overridden so far. Item 8 covers it.
- The updater downloads a new `LFTP4WIN-installer.cmd` but never runs it, so the three generated files stay as they were at install time. Item 9 covers it.
- The package list is in two places and differs: the skeleton's `system/.core-update-requirements` has `gnupg2`, `unzip`, `libjansson-devel`, `libjansson4` and `libiconv`, which the installer's `CYGWIN_PACKAGES` lacks. Item 10 covers it.
- The start-up block (`fstab`, `portable-init.sh`, `kageant`) is written by the installer and repeated in the skeleton's `Double Click Me - WinSCP Startup.cmd`. Item 4 covers it.
- `system/.core-update-excludes` names every path under `LFTP4WIN-CORE-master/`, so it only fits the `master` zip.
- `:download_with_vbs` uses `%INSTALL_ROOT%`, which is never set.
- The 32-bit branch may be dead: check at cygwin.com whether 32-bit Cygwin is still published before removing it.
- `README.md` names a different mirror from the installer, and says the terminal is ConEmu when the default is mintty.
- The update path (`LFTP4WIN-updater.cmd`, and `CORE_UPDATE` in `portable-init.sh`) has no test. Item 2 covers part of it.

## The owner's steps

These need no run of feature-dev, and no agent does them unasked.

- **Pushing.** Nothing is pushed. `pre-push` refuses until the owner runs `git config userdocs.allowPush true` in each repository. Design 10 gives the order: the installer's first four commits reach `master` before the skeleton's, because the skeleton's workflow needs `tests/Test-Install.ps1` on the installer branch it pairs with.
- **After the first push:** watch the workflows run on GitHub for the first time, then download the skeleton's branch zip and confirm that `export-ignore` leaves the same files out as `git archive` does.
- **Registry values left by test installs** on the development PC: say whether they are to be removed. Item 1 makes the test clean up after itself.
- **The manual check** in design 9, once milestone 1 is built.
