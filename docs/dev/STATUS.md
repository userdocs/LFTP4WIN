# Handoff status

This ledger covers both `LFTP4WIN` (here) and `../LFTP4WIN-CORE`. The rules are in `AGENTS.md`, the work is in `docs/dev/BACKLOG.md`, and what was found and decided in items 1 to 7 is in `docs/dev/archive/milestone-1.md`: read its section on a file before you change that file.

- **Nothing starts until the owner says so.** That covers starting a backlog item, and going from one phase of an item to the next where that phase waits for the owner.
- **Nothing is run on the owner's PC: use GitHub Actions** (`AGENTS.md` section 2, rule 7).
- **Scope, set by the owner on 2026-12-30:** the installer, how it unpacks the skeleton, and the Cygwin environment an install ends with. The WinSCP layer is not changed. ConEmu is set aside by the owner, and no agent starts it.
- **The owner's words of 2027-01-01:** the installer's one job is a portable Cygwin with nothing system-wide, configured before the user ever runs it. Streamlining is welcome.
- **Active branch:** `modernise` in both repositories, pushed to GitHub since 2027-01-01. `master` is not pushed to.

## Current state

- **Item in hand:** item 8, documentation and closing the milestone. Built as the owner chose on 2027-01-01, "small, fewer copies". Phase 6: the findings are with the owner.
- **Last completed:** item 7, on 2027-01-01.
- **Next:** the owner decides about the findings, then the check by hand.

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
- **Phase 6, findings of 2027-01-01, both branches read whole. Each was checked in the code. The owner has not decided yet.** Older than the milestone, and so also in `master` now, are 1, 2, 4 to 7 and most of 8.
  1. **A start can delete files outside the install.** `.core-cleanup` runs `rm -rf` on `../docs`, `../README.md`, `../LICENSE.txt` and `../.gitattributes`, from the current folder. With a `cd` in the user's `~/.bashrc`, or `CHERE_INVOKING` set in Windows and an old launcher, that is a folder of the user. Name the install folder in full instead.
  2. An update of the skeleton deletes `.gitattributes`, `LICENSE.txt` and `README.md` in `home` (or where a `cd` went), also when the download failed: `portable-init.sh`, its `rm -f` line.
  3. A new install with `INSTALL_LFTP4WIN_CORE=no` over one that has the skeleton writes a `portable-init.sh` that no longer runs `.core-cleanup`: no update, no reset of permissions, nothing put right after a move.
  4. Without the skeleton the updater still offers to update it, replaces the installer and its settings, and reports success.
  5. Documents say that `0` for the two sync settings means `lftp.conf`. It means one file at a time, not split.
  6. An update replaces `shortcuts.xml`, `contextMenu.xml` and `toolbarIcons.xml` of Notepad++, which the user may have changed.
  7. `.gitignore` of the skeleton ships to users.
  8. Small: the updater says "not signed" when the check could not run; two comments in the installer's settings (the package cache, `procps-ng`); a table of failures in the summary of the passing `lock` job; no word when a start moves the task, which a copy started first can take over; a stale pointer in the backlog.

## For milestone 2

- **Installs in use never get a new updater or launcher.** They run `system/.core-cleanup` at each start, and the newest `portable-init.sh` only after a new install. So what has to reach them goes into the skeleton.
- **Order for `master`:** the installer up to item 2, then the skeleton, then the rest of the installer. The installer's tests fail on `master` until the skeleton's part is there. Not tried: the installer that is on `master` today with the new skeleton.
- An update obeys the exclude list that is on disk before it, so a new line in it counts from the second update on.
- **Windows PowerShell 5.1** is an optional feature in the next Windows and gone in a later one (Microsoft, 2026-11-17). The installer takes `pwsh` when it is missing.
- **Traps in the tests:** a `$name` inside the block given to `Test-That` is the name of the check. `-Path`, `Start-Process -WorkingDirectory` and `Set-Acl` take `[x]` for a wildcard or miss a key: use `-LiteralPath` or .NET. `portable-init.sh` and the updater of an old install report success whatever happened, so check what is there.
- **Never tried:** a real standard user or a second signed-in user, real windows of WinSCP, ConEmu, Notepad++ and VSCode, FAT32 and exFAT, and a task with a saved password.

## Latest verification

- 2027-01-01, item 8 before its findings are fixed, on GitHub: the first time that every gate passes there. Here (`376eb63`): `install` (260 of 260), `compat` (90 of 90), `features` (124 of 124), `download` (34 of 34 in each PowerShell), `outside`, `lock` and `actions`. Skeleton (`e420282`): `install` and `compat` with the same counts, `zip` and `actions`. The check for `automation/6` and the zip check were seen to fail first. `actions/checkout` v7.0.1 is the newest, looked up that day, and `zizmor` 1.34.0 finds nothing in either workflow.
- The earlier ones are in `docs/dev/archive/milestone-1.md`.

## Completed milestones

None yet.
