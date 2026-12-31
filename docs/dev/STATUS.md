# Handoff status

This ledger covers both `LFTP4WIN` (here) and `../LFTP4WIN-CORE`.

- **Nothing starts until the owner says so.** The owner said this on 2026-12-29. It covers starting a backlog item, and going from one phase of an item to the next where that phase waits for the owner.
- **Workflow:** the `feature-dev` plugin, one backlog item at a time. The owner chose it on 2026-12-29 in place of the superpowers workflow, which is archived in `docs/dev/archive/superpowers/`.
- **Backlog:** `docs/dev/BACKLOG.md`: twelve items in two milestones. Item 1 is in hand. The owner asked on 2026-12-30 for the installer to be brought in line with current PowerShell, unattended as now, with no feature lost except obsolete ones such as 32-bit, and with security first: that is item 3, and the items after it moved up by one. Taking ConEmu out is not one of them: the owner asked for it on 2026-12-29 and set it aside on 2026-12-30, to handle later. What was found about it is kept under "Set aside by the owner" in the backlog, and no agent starts it.
- **Scope, set by the owner on 2026-12-30:** the installer, how it unpacks the skeleton, and the Cygwin environment an install ends with. The WinSCP custom commands and the scripts they run are not changed and must keep working. The rule is in both `AGENTS.md` files and at the top of the backlog. Item 1 touches none of them.
- **Active branch:** `modernise` in both repositories, local only. Neither is pushed: `pre-push` refuses until the owner runs `git config userdocs.allowPush true` in each.
- **Focus, agreed with the owner on 2026-12-28:** keep the Cygwin install to its own folder, in Cygwin's own way where there is one.
- **Requirement for that:** `docs/dev/archive/superpowers/specs/2026-12-28-install-isolation-design.md`, approved by the owner on 2026-12-28, including the user-name change in its section 6.1. It is archived with the workflow that produced it, and what it decides still stands.

## Current state

- **Item in hand:** item 1, a test that fails when an install changes anything outside its folder. The owner started it on 2026-12-29.
- **Phase:** 6, review. Phase 5 is done: the install test uses the helper, and both calls of Cygwin setup have `--no-write-registry`.
- **Models:** the owner said on 2026-12-31 that nothing runs on Fable. The session runs on Opus and writes the code, and subagents follow the routing table in `CLAUDE.md`. Item 1 changes the generated updater and removes registry values, so its phase 6 reviewers are on the table's opus / high row.
- **Last completed:** the move to feature-dev.
- **Next:** the owner decides what happens to the findings of the review.

## Decisions for the item in hand

Keep here, in a few lines: the owner's answers from phase 3, the approach the owner chose in phase 4, and what the owner decided about the findings in phase 6. A session that is cleared in the middle of an item picks up from this.

- **Phase 3:** nothing was open. Design 2, 7.1 and 7.7 settle what is watched, what is allowed and where `--no-write-registry` goes, so the owner was asked nothing.
- **Phase 4:** three proposals were put to the owner on 2026-12-29, beside plan task 1: everything inline in `Test-Install.ps1`; a shared helper with a self-test gate that needs no install; a helper with one check per watched kind and fuller reporting. Recommended: the shared helper with its self-test.
- **Chosen by the owner on 2026-12-30: the shared helper.** `tests/Outside.ps1` is dot-sourced and holds the readers, a pure compare and the registry clean-up. `tests/Test-Outside.ps1` is its self-test, with no install, as a new gate named `outside`. Everything is read through .NET and COM. One failing check is recorded for each difference, and the outside section is the last one before the summary. Environment values are shown as a hash only. The clean-up removes only what was absent before the run.
- **Put to the owner with it, as separable, and not refused:** a profile folder is compared by the names of its direct children, with time and size for direct files only; `Invoke-InstalledBash` clears `CHERE_INVOKING`; a `rootdir` value that a run changed is put back as it was.
- **Order agreed in the proposal:** self-test first, then the helper, then the gate; confirm `--no-write-registry` against the live setup; wire `Test-Install.ps1` and see it fail on `setup\rootdir`, `setup\x86_64\rootdir` and the updater check, and on nothing else; then add the option to both setup calls and see 51 of 51.
- **Changed while building:** the desktop is read one level deep, and only the Start menus with their subfolders. The owner keeps an LFTP4WIN install on the desktop of the development PC, and walking it took 6 of the 12 seconds a snapshot needed. A snapshot now takes half a second.

Found in phase 2, for whoever builds it:

- Setup writes two values without the option: `setup\rootdir` and `setup\x86_64\rootdir`. Read from setup's source through a summarising tool, and seen in the registry here.
- `tests/Test-Lock.ps1` gives a waiting run 60 seconds to end, both snapshots included. Measured here: `Get-ScheduledTask` 2.3 s against 0.09 s through `Schedule.Service`, and 8.2 s to list 481 shortcuts with `Get-ChildItem -Recurse`.
- The GitHub runner is elevated, so the `Installations` value goes to `HKLM` there and to `HKCU` here.
- `--no-write-registry` is confirmed: the `--help` of the live `setup-x86_64.exe` lists it (2026-12-31, checked against the checksum on cygwin.org).

## Open, not blocking

- The workflows have never run on GitHub, because nothing is pushed.
- The skeleton's `export-ignore` lines are proven with `git archive` only.
- Test installs made before item 1 left 8 values under `HKCU\Software\Cygwin\Installations` on the development PC (the ones naming `lftp4win-test-*` or `scratchpad`), and `setup\rootdir` and `setup\x86_64\rootdir` still name one of them. The other 20 values there are the owner's. The owner has been asked whether to remove the 8 and the two. Installs from now on leave none.
- The rest is under "The owner's steps" and "Loose ends" in the backlog.

## Cautions

- Do not run `system/scripts/lftpsync.sh` to probe an install: with empty settings it starts an `lftp` that waits for ever.
- Do not run `help/remove usb.cmd` to probe an install: it stops programs by name across the whole PC.

## Latest verification

- 2026-12-31, item 1, each repository on its own. Before the option was added, `install` failed on `setup\rootdir`, `setup\x86_64\rootdir` and the updater check, and on nothing else. With it, here: `install` (51 of 51), `lock`, `outside` and `actions` pass. Skeleton: `install` (51 of 51) and `actions` pass. The generated updater was read, not run.
- 2026-12-29, after the move to feature-dev: `actions` passes in both repositories. `install` and `lock` were not run again: no installer file, test or shipped skeleton file changed. `git archive` of the skeleton holds nothing under `docs/dev`.
- 2026-12-28, on the files of the tooling commit, each repository run on its own. Here: `install` (49 of 49 checks), `lock` and `actions` pass. Skeleton: `install` (49 of 49) and `actions` pass.

## Completed milestones

None yet.
