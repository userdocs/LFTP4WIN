# Handoff status

> **Archived on 2026-12-29.** The ledger is now `docs/dev/STATUS.md`. Paths below are as they were.

This ledger covers both `LFTP4WIN` (here) and `../LFTP4WIN-CORE`.

- **Active branch:** `modernise` in both repositories, local only. Neither is pushed: `pre-push` refuses until the owner runs `git config userdocs.allowPush true` in each.
- **Focus, agreed with the owner on 2026-12-28:** keep the Cygwin install to its own folder, in Cygwin's own way where there is one.
- **Design:** `docs/superpowers/specs/2026-12-28-install-isolation-design.md`, approved by the owner on 2026-12-28, including the user-name change in its section 6.1.
- **Active plan:** `docs/superpowers/plans/2026-12-28-install-isolation.md`, eight tasks, none started. The owner has not yet read it or chosen how it is run.

## Current state

- **Last completed task:** the isolation plan, written from the approved design.
- **Next task up:** the owner reads the plan and chooses how to run it. Then task 1. Build nothing before that.
- **Open, not blocking:**
  - The workflows have never run on GitHub, because nothing is pushed.
  - The skeleton's `export-ignore` lines are proven with `git archive` only. Once pushed, download the branch zip from GitHub and confirm it leaves the same files out.
  - The skeleton's workflow needs `tests/Test-Install.ps1` on the installer branch it pairs with, so the installer reaches `master` first.
  - The update path (`LFTP4WIN-updater.cmd`, and `CORE_UPDATE` in `portable-init.sh`) has no test. The design adds a compatibility check that covers part of it.
  - Test installs on the development PC each leave a value under `HKCU\Software\Cygwin\Installations`, and the last one sets `setup\rootdir`. The owner has been asked whether to remove them. The design's test cleans up after itself.
- **Latest verification:** 2026-12-28, on the files of the tooling commit, each repository run on its own. Here: `install` (49 of 49 checks), `lock` and `actions` pass. Skeleton: `install` (49 of 49) and `actions` pass. The design commits change documents only; `actions` was run again for them.

## After isolation (outline, not approved)

1. Let the updater take the skeleton from a chosen source too. The installer already can (`LFTP4WIN_CORE_URL`).
2. Move the terminal launcher, updater and `portable-init.sh` into the skeleton as real files, so an update refreshes them.
3. Keep one Cygwin package list, in the skeleton, read by install and update.
4. Trim the installer to: fetch Cygwin setup, run it, unpack the skeleton, hand over.

## Found while reading the code (2026-12-28)

- The installer, and the `portable-init.sh` it writes, have the skeleton's `master.zip` URL fixed in them. Only the installer's copy can be overridden so far.
- The updater downloads a new `LFTP4WIN-installer.cmd` but never runs it, so the three generated files stay as they were at install time.
- The package list is in two places and differs: the skeleton's `system/.core-update-requirements` has `gnupg2`, `unzip`, `libjansson-devel`, `libjansson4` and `libiconv`, which the installer's `CYGWIN_PACKAGES` lacks.
- The start-up block (`fstab`, `portable-init.sh`, `kageant`) is written by the installer and repeated in the skeleton's `Double Click Me - WinSCP Startup.cmd`.
- `system/.core-update-excludes` names every path under `LFTP4WIN-CORE-master/`, so it only fits the `master` zip.
- `:download_with_vbs` uses `%INSTALL_ROOT%`, which is never set.
- The 32-bit branch may be dead: check at cygwin.com whether 32-bit Cygwin is still published before removing it.
- `README.md` names a different mirror from the installer, and says the terminal is ConEmu when the default is mintty.
- Do not run `system/scripts/lftpsync.sh` to probe an install: with empty settings it starts an `lftp` that waits for ever.

## Completed milestones

None yet.
