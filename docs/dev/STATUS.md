# Handoff status

This ledger covers both `LFTP4WIN` (here) and `../LFTP4WIN-CORE`.

- **Nothing starts until the owner says so.** The owner said this on 2026-12-29. It covers starting a backlog item, and going from one phase of an item to the next where that phase waits for the owner.
- **Workflow:** the `feature-dev` plugin, one backlog item at a time. The owner chose it on 2026-12-29 in place of the superpowers workflow, which is archived in `docs/dev/archive/superpowers/`.
- **Backlog:** `docs/dev/BACKLOG.md`: twelve items in two milestones. Items 1 and 2 are done. The owner asked on 2026-12-30 for the installer to be brought in line with current PowerShell, unattended as now, with no feature lost except obsolete ones such as 32-bit, and with security first: that is item 3, and the items after it moved up by one. Taking ConEmu out is not one of them: the owner asked for it on 2026-12-29 and set it aside on 2026-12-30, to handle later. What was found about it is kept under "Set aside by the owner" in the backlog, and no agent starts it.
- **Scope, set by the owner on 2026-12-30:** the installer, how it unpacks the skeleton, and the Cygwin environment an install ends with. The WinSCP custom commands and the scripts they run are not changed and must keep working. The rule is in both `AGENTS.md` files and at the top of the backlog.
- **Active branch:** `modernise` in both repositories, local only. Neither is pushed: `pre-push` refuses until the owner runs `git config userdocs.allowPush true` in each.
- **Focus, agreed with the owner on 2026-12-28:** keep the Cygwin install to its own folder, in Cygwin's own way where there is one.
- **Requirement for that:** `docs/dev/archive/superpowers/specs/2026-12-28-install-isolation-design.md`, approved by the owner on 2026-12-28, including the user-name change in its section 6.1. It is archived with the workflow that produced it, and what it decides still stands.

## Current state

- **Item in hand:** item 3, the installer in current PowerShell. The owner started it on 2026-12-31.
- **Phase:** 3, the questions are with the owner. Nothing is built.
- **Last completed:** item 2, on 2026-12-31. The owner had every finding of its review fixed.
- **Models:** the owner said on 2026-12-31 that nothing runs on Fable. The session runs on Opus and writes the code, and subagents follow the routing table in `CLAUDE.md`.
- **Next:** the owner answers the questions of phase 3.

## Decisions for the item in hand

Keep here, in a few lines: the owner's answers from phase 3, the approach the owner chose in phase 4, and what the owner decided about the findings in phase 6. A session that is cleared in the middle of an item picks up from this.

- **Phase 3:** asked on 2026-12-31: the form of the installer, how the skeleton is checked, whether the generated files change now, `apt-cyg`, `--insecure` in `home/.curlrc`, and what is obsolete. Nothing decided yet beyond the item's own "Already decided" line.

Found in phase 2, on 2026-12-31. **Tried** means it was run, the rest was read.

- **Windows PowerShell 5.1 is on its way out.** Microsoft announced it on 2026-11-17 ([KB5137172](https://support.microsoft.com/servicing/os/windows/docs/2026/11/kb5137172-windows-powershell-5-1-deprecation)): supported now, and in Windows 11 26H2 as always; an optional feature, on by default, in the next Windows; gone in a later one, with no date. So whatever starts the installer has to take `pwsh` when `powershell.exe` is not there.
- **One file can be both** batch and PowerShell. Tried in a folder named with a space, brackets, `&`, `!` and an accent, with 5.1 and 7.7.1, exit code passed on. An updater in use fetches `LFTP4WIN-installer.cmd` alone, and `tests/Test-Install.ps1` copies that one file, so an installer in two files reaches neither whole.
- **5.1 started from PowerShell 7** inherits `PSModulePath` and cannot load `Get-AuthenticodeSignature`. Tried. Clearing the variable first is enough. The install test starts it that way.
- **Cygwin's setup** (2.941 now) checks the signature of the package list and the hash of every package itself, so a mirror need not be trusted. The program is signed, `Valid` in both PowerShells and timestamped, `cygwin.com/sha512.sum` holds its hash, and there is a `.sig` file beside it.
- **GitHub does not promise the bytes** of `archive/<commit>.zip`, so a fixed hash of one can break. Release assets keep theirs, and the releases API gives a `digest` for each.
- **The dates for the fallbacks:** `curl` and `tar` are in Windows since Insider build 17063 of December 2017. VBScript is off by default from about 2027. The default execution policy on a client is `Restricted`; `-ExecutionPolicy Bypass` goes past it, but not past Group Policy.
- **Bugs of today's installer, tried:** a folder with a space in its name fails, though `README.md` says it works; a page that says "404" is taken for the skeleton's zip; a program named `curl` beside the installer is run in place of the real one; a failed download does not stop the install.
- **Bugs, read:** the proxy is never given to Cygwin's setup. `system/etc/group` and `passwd` are written relative to the current folder, which is another one when it is started as administrator. `docs`, `README.md` and `LICENSE.txt` in the folder are deleted even when they are the user's. An offline start leaves `~/bin/apt-cyg` empty.
- **An update runs a program that nothing checked.** The updater fetches Cygwin's setup with the `curl` of the install, which reads `--insecure` in `home/.curlrc`, and runs it. `curl -q` skips that file for one call. Installs in use keep the updater they have, and updates leave `home` alone.
- **`home/.curlrc` is also read** by the two notification functions in `system/etc/bash.bashrc`, which a WinSCP command calls, and by what users type. All the addresses in the skeleton are public ones with real certificates.
- **Nothing in the skeleton uses `apt-cyg`.** `README.md` offers it to users. It is fetched from another project's `master` at every start, and that project has no releases.
- **The generated files take little from the settings:** the user name, the name of Cygwin's setup, and whether the skeleton is installed.
- **No check today** for `--debug`, the proxy, the package manager, an install without the skeleton, other settings, a failing install, a second install over the first, a start from another folder, or a folder with a space.

## What item 2 left for later items

- `tests/Test-Compat.ps1`, the `compat` gate, makes an install from the commits that were on `master` on 2026-12-31 (installer `acb97f07033fc08a404cd58c283f54fd322e9421`, skeleton `6138e2892d77f59042fbf4812b3f3425644d50bc`) and updates it twice with its own updater, the second time in a renamed folder. `tests/Common.ps1` holds what it shares with the install test. The snapshot variables and the `finally` stay at script level in each test: assigned inside a function they are lost, and the registry is then not restored.
- `portable-init.sh` and the updater of an old install report success whatever happened. Check what is there afterwards, not the exit code.
- An update obeys the exclude list that is on disk before it, so a fault in a new list shows only at the second update.
- The test names the line in each launcher that opens a window, the files that are the user's, and the files that are not installed. An item that changes one of those changes the test too.
- It does not check the user name, because item 4 changes it, and it does not update Cygwin itself.
- `tests/Test-Lock.ps1` uses a temp folder, and so a lock, of its own.
- To see the checks fail, give `-CorePath` a clone of the skeleton with breaks in it. The clone needs a Git name and address, or `git stash create` fails and the breaks are left out without a word.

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

- 2026-12-31, item 2 as finished, each repository on its own. Here: `install` (52 of 52), `compat` (72 of 72), `lock`, `outside` and `actions` pass. Skeleton: `install`, `compat` and `actions` pass, with the same counts. On clones of the skeleton with breaks in them, under Windows PowerShell, each break makes its own checks fail and no others, a lost `PATH` and an exclude list that names too much among them. `zizmor` 1.34.0 finds nothing in either workflow. The workflows have not run on GitHub.
- 2026-12-31, item 1, each repository on its own. Before the option was added, `install` failed on `setup\rootdir`, `setup\x86_64\rootdir` and the updater check, and on nothing else. As finished, here: `install` (52 of 52), `lock`, `outside` and `actions` pass. Skeleton: `install` (52 of 52) and `actions` pass. An install through a junction also passes 52 of 52. The generated updater was read, not run.
- 2026-12-29, after the move to feature-dev: `actions` passes in both repositories. `install` and `lock` were not run again: no installer file, test or shipped skeleton file changed. `git archive` of the skeleton holds nothing under `docs/dev`.
- 2026-12-28, on the files of the tooling commit, each repository run on its own. Here: `install` (49 of 49 checks), `lock` and `actions` pass. Skeleton: `install` (49 of 49) and `actions` pass.

## Completed milestones

None yet.
