# Handoff status

This ledger covers both `LFTP4WIN` (here) and `../LFTP4WIN-CORE`. The rules are in `AGENTS.md`, the work is in `docs/dev/BACKLOG.md`, and what was found and decided in items 1 to 8 is in `docs/dev/archive/milestone-1.md`: read its section on a file before you change that file.

- **Nothing starts until the owner says so.** That covers starting a backlog item, and going from one phase of an item to the next where that phase waits for the owner.
- **Nothing is run on the owner's PC: use GitHub Actions** (`AGENTS.md` section 2, rule 7).
- **Scope, set by the owner on 2026-12-30:** the installer, how it unpacks the skeleton, and the Cygwin environment an install ends with. The WinSCP layer is not changed. ConEmu is set aside by the owner, and no agent starts it.
- **The owner's words of 2027-01-01:** the installer's one job is a portable Cygwin with nothing system-wide, configured before the user ever runs it. Streamlining is welcome.
- **Active branch:** `modernise` in both repositories, pushed to GitHub since 2027-01-01. `master` is not pushed to.

## Current state

- **Item in hand:** none. Milestone 1 is finished in both repositories.
- **Last completed:** item 8, on 2027-01-01.
- **`master` waits for the owner's own test, on their PC.** They said so on 2027-01-01. They install from `modernise` with `LFTP4WIN_CORE_URL` set to `https://github.com/userdocs/LFTP4WIN-CORE/archive/modernise.zip`. Updating the core files of that install would fetch the old skeleton from `master`, so that waits for the push.
- **Next, all the owner's:** the check by hand and the push to `master`, both in the backlog under "The owner's steps". A start with the skeleton that is on `master` today can delete files outside the install (item 8, finding 1, in the archive), and installs in use get the fix at their next update of the skeleton. Then milestone 2, which is only an outline.

## For milestone 2

- **Installs in use never get a new updater or launcher.** They run `system/.core-cleanup` at each start, and the newest `portable-init.sh` only after a new install. So what has to reach them goes into the skeleton.
- **Order for `master`:** the skeleton, then at once the installer. The backlog has the steps and what was tried.
- An update obeys the exclude list that is on disk before it, so a new line in it counts from the second update on.
- **Windows PowerShell 5.1** is an optional feature in the next Windows and gone in a later one (Microsoft, 2026-11-17). The installer takes `pwsh` when it is missing.
- **Traps in the tests:** a `$name` inside the block given to `Test-That` is the name of the check. `-Path`, `Start-Process -WorkingDirectory` and `Set-Acl` take `[x]` for a wildcard or miss a key: use `-LiteralPath` or .NET. `portable-init.sh` and the updater of an old install report success whatever happened, so check what is there.
- **Never tried:** a real standard user or a second signed-in user, real windows of WinSCP, ConEmu, Notepad++ and VSCode, FAT32 and exFAT, and a task with a saved password.

## Latest verification

- 2027-01-01, what users meet while `master` is pushed, on GitHub. Here (`a3b97bf`): every gate passes, `compat` with its new last stage (124 of 124), the others as below. The live pairings are in the backlog under "The owner's steps" (runs 53191347788 of the skeleton and 53191169461 here).
- 2027-01-01, item 8 and the milestone as finished, on GitHub. Here (`e5cdc54`): `install` (269 of 269), `compat` (93 of 93), `features` (133 of 133), `download` (34 of 34 in each PowerShell), `outside`, `lock` and `actions` pass. Skeleton (`5f3c141`): `install` and `compat` with the same counts, `zip` and `actions`. Only documents under `docs/dev` changed after that. `actions/checkout` v7.0.1 was the newest that day, and `zizmor` 1.34.0 found nothing in either workflow. In the skeleton, `git diff master -- system/applications/winscp system/scripts home/extensions` shows only the one extension that the owner agreed to.
- The earlier ones are in `docs/dev/archive/milestone-1.md`.

## Completed milestones

- **Milestone 1, the install keeps to its folder**, on 2027-01-01: items 1 to 8. `docs/dev/archive/milestone-1.md`.
