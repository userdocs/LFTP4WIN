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

- **Item in hand:** item 2, a check that an older install still works. The owner started it on 2026-12-31.
- **Phase:** 4 is done: the owner chose the approach on 2026-12-31. Phase 5 has not started. Nothing is built.
- **Last completed:** item 1, on 2026-12-31.
- **Models:** the owner said on 2026-12-31 that nothing runs on Fable. The session runs on Opus and writes the code, and subagents follow the routing table in `CLAUDE.md`.
- **Next:** the owner says when implementation, phase 5, begins.

## Decisions for the item in hand

Keep here, in a few lines: the owner's answers from phase 3, the approach the owner chose in phase 4, and what the owner decided about the findings in phase 6. A session that is cleared in the middle of an item picks up from this.

- **Phase 3:** nothing was open. Design 8 settles what must hold. "On `master` today" is pinned: installer `acb97f07033fc08a404cd58c283f54fd322e9421`, skeleton `6138e2892d77f59042fbf4812b3f3425644d50bc`.
- **Phase 4:** three proposals were put to the owner on 2026-12-31, beside plan task 2. All three run the old install's own updater and launchers, prove the update with a marker file, check effects and not exit codes, and give `tests/Test-Lock.ps1` a lock file of its own through a new `-LockPath`.
  - Smallest change: `tests/Test-Compat.ps1` alone, about 60 lines repeated from the install test; one update.
  - Shared code: everything the two tests have in common moves to `tests/Common.ps1`; one update.
  - Most coverage: a small `tests/Common.ps1` with the lock, the packing and the checks; two updates and a renamed folder; every shipped file compared; in the workflows each test on a runner of its own.
- **Chosen by the owner on 2026-12-31: most coverage.**
  - `tests/Common.ps1` holds only what both tests must agree on: `Enter-InstallTestLock`, `New-CoreArchive` with an optional marker file, `Test-That`, `Complete-Checks`. The snapshot variables and the `finally` stay at script level in each test: assigned inside a function they are lost, and the registry is then not restored.
  - Stages of `tests/Test-Compat.ps1`: old install; start from the terminal launcher; plant user settings; update 1; start from the terminal launcher and from `Double Click Me`; rename the folder; update 2; start again. Each start checks home, `getent`, `ssh -G`, `lftp`, the shell functions, the ssh-pageant socket and the output for errors. Each update checks the marker and the planted settings, and the first compares every shipped file. The user name is not checked, because item 4 changes it.
  - Workflows: one job with a matrix of the two scripts, a runner each, 30 minutes.
- **Order:** see `Test-Lock.ps1` fail for want of `-LockPath`; take out `Common.ps1` and show that the install test does the same as before; write `Test-Compat.ps1` and see its checks fail against a scratch clone of the skeleton with breaks in it; gates, workflows, documents.
- **Not measured:** an old install after its folder is renamed. If that fails today, it is a finding for the owner, not something to work around.

Measured on 2026-12-31 with a throwaway old install, for whoever builds it:

- The old installer run with `< nul` exits 0 after 156 s. The old updater, fed `n` and `n` from a file, updates the skeleton from a `file:///cygdrive/...` zip in 15 s, once the one URL line in the installed `system/portable-init.sh` names it.
- Copies of `LFTP4WIN-terminal.cmd` and `Double Click Me - WinSCP Startup.cmd`, with the line that opens the window replaced by `bash -li <script>`, run in 3 to 6 s with no window. Home, `getent`, `ssh -G`, `lftp`, the shell functions and the ssh-pageant socket are all right in them.
- `portable-init.sh` and the updater report success whatever happened.
- An update obeys the exclude list that is on disk before it, so a wrong new list shows only at the second update.
- With a second real install among the gates, `Test-Lock.ps1` can lose the lock to it and fail.
- `zizmor` 1.34.0 reports four findings in each `test-install.yml` as it is: `actions/checkout` pinned by tag, twice, and credentials kept, twice. Item 2 edits both files, so it fixes them.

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
