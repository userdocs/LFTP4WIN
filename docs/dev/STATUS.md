# Handoff status

This ledger covers both `LFTP4WIN` (here) and `../LFTP4WIN-CORE`.

- **Nothing starts until the owner says so.** The owner said this on 2026-12-29. It covers starting a backlog item, and going from one phase of an item to the next where that phase waits for the owner.
- **Workflow:** the `feature-dev` plugin, one backlog item at a time. The owner chose it on 2026-12-29 in place of the superpowers workflow, which is archived in `docs/dev/archive/superpowers/`.
- **Backlog:** `docs/dev/BACKLOG.md`: twelve items in two milestones. Item 1 is done. The owner asked on 2026-12-30 for the installer to be brought in line with current PowerShell, unattended as now, with no feature lost except obsolete ones such as 32-bit, and with security first: that is item 3, and the items after it moved up by one. Taking ConEmu out is not one of them: the owner asked for it on 2026-12-29 and set it aside on 2026-12-30, to handle later. What was found about it is kept under "Set aside by the owner" in the backlog, and no agent starts it.
- **Scope, set by the owner on 2026-12-30:** the installer, how it unpacks the skeleton, and the Cygwin environment an install ends with. The WinSCP custom commands and the scripts they run are not changed and must keep working. The rule is in both `AGENTS.md` files and at the top of the backlog.
- **Active branch:** `modernise` in both repositories, local only. Neither is pushed: `pre-push` refuses until the owner runs `git config userdocs.allowPush true` in each.
- **Focus, agreed with the owner on 2026-12-28:** keep the Cygwin install to its own folder, in Cygwin's own way where there is one.
- **Requirement for that:** `docs/dev/archive/superpowers/specs/2026-12-28-install-isolation-design.md`, approved by the owner on 2026-12-28, including the user-name change in its section 6.1. It is archived with the workflow that produced it, and what it decides still stands.

## Current state

- **Item in hand:** none. Item 1 was finished on 2026-12-31.
- **Models:** the owner said on 2026-12-31 that nothing runs on Fable. The session runs on Opus and writes the code, and subagents follow the routing table in `CLAUDE.md`.
- **Next:** item 2, a check that an older install still works, when the owner says so.

## Decisions for the item in hand

Keep here, in a few lines: the owner's answers from phase 3, the approach the owner chose in phase 4, and what the owner decided about the findings in phase 6. A session that is cleared in the middle of an item picks up from this.

None: no item is in hand.

## What item 1 left for later items

- `tests/Outside.ps1` holds the readers, the compare and the registry clean-up. `tests/Test-Outside.ps1`, the `outside` gate, checks it with no install, in PowerShell 7 and Windows PowerShell.
- Watched in the profile: a fixed list of names, each one level deep, and lftp's own folders under `.cache`, `.config` and `.local\share`. The desktop is read one level deep, because an install kept there takes seconds to walk and changes by itself. The Start menus are read in full.
- Cygwin setup without `--no-write-registry` writes `setup\rootdir` and `setup\x86_64\rootdir`. `cygwin1.dll` always writes one value under `Installations`, with the real path of the folder: in `HKLM` when elevated, as on the GitHub runner, else in `HKCU`.
- `tests/Test-Lock.ps1` gives a waiting run 60 seconds to end. A snapshot takes half a second. `Get-ScheduledTask` and a recursive `Get-ChildItem` took over 10.
- Since PowerShell 7.5, `[Environment]::SetEnvironmentVariable($name, $null)` leaves an empty variable. Use `Remove-Item Env:`.
## Open, not blocking

- The workflows have never run on GitHub, because nothing is pushed.
- The skeleton's `export-ignore` lines are proven with `git archive` only.
- Test installs made before item 1 left 8 values under `HKCU\Software\Cygwin\Installations` on the development PC (the ones naming `lftp4win-test-*` or `scratchpad`), and `setup\rootdir` and `setup\x86_64\rootdir` still name one of them. The other 20 values there are not from the tests. The owner has been asked whether to remove the 8 and the two. The test now takes back what it caused; an install that is kept and started later writes its one value again.
- The rest is under "The owner's steps" and "Loose ends" in the backlog.

## Cautions

- Do not run `system/scripts/lftpsync.sh` to probe an install: with empty settings it starts an `lftp` that waits for ever.
- Do not run `help/remove usb.cmd` to probe an install: it stops programs by name across the whole PC.

## Latest verification

- 2026-12-31, item 1, each repository on its own. Before the option was added, `install` failed on `setup\rootdir`, `setup\x86_64\rootdir` and the updater check, and on nothing else. As finished, here: `install` (52 of 52), `lock`, `outside` and `actions` pass. Skeleton: `install` (52 of 52) and `actions` pass. An install through a junction also passes 52 of 52. The generated updater was read, not run.
- 2026-12-29, after the move to feature-dev: `actions` passes in both repositories. `install` and `lock` were not run again: no installer file, test or shipped skeleton file changed. `git archive` of the skeleton holds nothing under `docs/dev`.
- 2026-12-28, on the files of the tooling commit, each repository run on its own. Here: `install` (49 of 49 checks), `lock` and `actions` pass. Skeleton: `install` (49 of 49) and `actions` pass.

## Completed milestones

None yet.
