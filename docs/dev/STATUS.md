# Handoff status

This ledger covers both `LFTP4WIN` (here) and `../LFTP4WIN-CORE`.

- **Nothing starts until the owner says so.** The owner said this on 2026-12-29. It covers starting a backlog item, and going from one phase of an item to the next where that phase waits for the owner.
- **Workflow:** the `feature-dev` plugin, one backlog item at a time. The owner chose it on 2026-12-29 in place of the superpowers workflow, which is archived in `docs/dev/archive/superpowers/`.
- **Backlog:** `docs/dev/BACKLOG.md`: twelve items in two milestones, none started. The owner added item 3, taking ConEmu out, on 2026-12-29: items after it moved up by one.
- **Active branch:** `modernise` in both repositories, local only. Neither is pushed: `pre-push` refuses until the owner runs `git config userdocs.allowPush true` in each.
- **Focus, agreed with the owner on 2026-12-28:** keep the Cygwin install to its own folder, in Cygwin's own way where there is one.
- **Requirement for that:** `docs/dev/archive/superpowers/specs/2026-12-28-install-isolation-design.md`, approved by the owner on 2026-12-28, including the user-name change in its section 6.1. It is archived with the workflow that produced it, and what it decides still stands.

## Current state

- **Item in hand:** none.
- **Phase:** none.
- **Last completed:** the move to feature-dev. The superpowers documents and agents are archived, the instructions are rewritten and the backlog is written. Nothing was built.
- **Next:** the owner says which item to start. The first is item 1.

## Decisions for the item in hand

None yet. While an item runs, keep here, in a few lines: the owner's answers from phase 3, the approach the owner chose in phase 4, and what the owner decided about the findings in phase 6. A session that is cleared in the middle of an item picks up from this.

## Open, not blocking

- The workflows have never run on GitHub, because nothing is pushed.
- The skeleton's `export-ignore` lines are proven with `git archive` only.
- Test installs on the development PC each left a value under `HKCU\Software\Cygwin\Installations`, and the last one set `setup\rootdir`. The owner has been asked whether to remove them.
- The rest is under "The owner's steps" and "Loose ends" in the backlog.

## Cautions

- Do not run `system/scripts/lftpsync.sh` to probe an install: with empty settings it starts an `lftp` that waits for ever.
- Do not run `help/remove usb.cmd` to probe an install: it stops programs by name across the whole PC.

## Latest verification

- 2026-12-29, after the move to feature-dev: `actions` passes in both repositories. `install` and `lock` were not run again: no installer file, test or shipped skeleton file changed. `git archive` of the skeleton holds nothing under `docs/dev`.
- 2026-12-28, on the files of the tooling commit, each repository run on its own. Here: `install` (49 of 49 checks), `lock` and `actions` pass. Skeleton: `install` (49 of 49) and `actions` pass.

## Completed milestones

None yet.
