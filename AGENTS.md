# LFTP4WIN installer: agent instructions

## 1. Project goal

One file, `LFTP4WIN-installer.cmd`, batch at its top and PowerShell below, that installs a portable Cygwin with lftp into its own folder and unpacks the `userdocs/LFTP4WIN-CORE` skeleton over it, for Windows users who want lftp driven from WinSCP without installing anything system-wide. It is developed as a pair with LFTP4WIN-CORE: the installer writes the launchers and updater, and the skeleton supplies the applications, scripts and settings they use.

- **Workflow:** the `feature-dev` plugin, one backlog item at a time (section 4). **Nothing starts until the owner says so.**
- **Backlog:** `docs/dev/BACKLOG.md`
- **Handoff ledger:** `docs/dev/STATUS.md`
- **Archive:** `docs/dev/archive/superpowers/` holds the earlier workflow's design and plan. The design is still the requirement for milestone 1 of the backlog. The plan is not followed.
- **Workflow skill:** `.agents/skills/lftp4win-dev-workflow/SKILL.md` (Claude reaches it through `.claude/skills/lftp4win-dev-workflow/SKILL.md`)

## 2. Non-negotiable rules

1. **Git authorship (`userdocs` only).**
   - Every commit is authored and committed as `userdocs <16525024+userdocs@users.noreply.github.com>`. No other account commits or pushes here.
   - The hooks in `tools/dev/hooks/` enforce this. A fresh clone needs `pwsh tools/dev/install-hooks.ps1` once. Never use `--no-verify`, and never change the identity to get past a hook.
   - Before a `gh` command, use the owner's token for that command only: `$env:GH_TOKEN = gh auth token -u userdocs`. Do not switch the active `gh` account.
2. **No pushes until the owner says so.** `origin` is `userdocs/LFTP4WIN`, a public repository whose `master` is live: installed updaters download `LFTP4WIN-installer.cmd` from it. Never push to `master`, change the remotes or open a pull request unless the owner asks. `pre-push` refuses every push until the owner runs `git config userdocs.allowPush true`.
3. **LF line endings, except batch files.** `.gitattributes` stores `*.cmd` and `*.bat` exactly as they are on disk, and they must stay CRLF: the installer is downloaded as a raw file, and `cmd` misreads labels in a file with LF endings.
4. **No secrets or private source material in Git.** Keep signing keys, tokens and `reference-materials/` out of commits.
5. **Test first.** Write the failing test, then the code. Never claim a result without having run the gate.
6. **Versions and documentation come from the live source, never from memory or a cache.** This matters most for GitHub.
   - Before writing or changing a version number, look up the newest release now, in the package's own registry or with `gh api repos/<owner>/<repo>/releases/latest`. For a GitHub Action, run `pwsh tools/dev/check-actions.ps1` after writing it: a refusal names the newest version.
   - Before writing or changing anything under `.github/`, read the current page on `docs.github.com` for the settings you use, and use only runner labels that [runner-images](https://github.com/actions/runner-images) lists as current.
   - Documentation servers such as Context7 answer from their own index. Use them to find things, then confirm versions, options and deprecations at the source.
   - Every GitHub Action must be at its newest release. `tools/dev/check-actions.ps1` asks GitHub on every commit that touches a workflow, on every push and in the gates, and fails on an old one. A `SKIP` line means it could not tell, so look that action up yourself. It cannot see runner labels or settings, so read the build's warnings too and fix them.

### Installer rules

- Work on `modernise`, not `master`.
- **This repository is half of a pair.** The other half is `userdocs/LFTP4WIN-CORE`, the skeleton, checked out beside this one as `../LFTP4WIN-CORE` and on a branch with the same name. Read its `AGENTS.md` before changing it. Work that spans both is designed, planned and tracked here, in `docs/dev/`.
- **Installs already in use fetch `master` of both repositories.** Their updater was written when they were installed and is never replaced, so a change must keep working with an older `LFTP4WIN-updater.cmd` and with the other repository's `master`. A plan for a change that spans both says which repository lands first.
- `LFTP4WIN-installer.cmd` is a batch file and a PowerShell script at once. The batch part holds the settings, as `set` lines that users edit, and starts PowerShell. The rest runs in Windows PowerShell 5.1 and in PowerShell 7, so write for both. Nothing from the command line or a folder name may become code: values go through the environment.
- It writes `LFTP4WIN-updater.cmd`, `LFTP4WIN-terminal.cmd` and `system/portable-init.sh` from the texts in its `Get-...Text` functions. `tests/golden/` has the result, byte for byte. A change to one of them changes its golden file in the same commit, so that the diff shows what users get. `Set-CygwinConfig` writes `system/etc/fstab` and `nsswitch.conf`, which have golden files too. The text of `fstab` is in four places that must be equal: there, `tests/golden/fstab`, and the skeleton's `system/etc/fstab` and `system/.core-cleanup`. The functions that check Cygwin's signature and reset permissions are copied into the updater. `Reset-Permission` is also in the skeleton's `system/.core-cleanup`, where the start and `help/troubleshooting - ownership.cmd` take it from. A test keeps the two texts equal.
- Every download is checked before it is used, and there is no switch to turn a check off. `Test-Features.ps1` and `Test-Download.ps1` try to get past the checks. Never let `Test-Features.ps1` reach the real `curl.exe` or Cygwin's setup: it takes no lock.
- Users start the installer by double-clicking it in the folder to install into, without administrator rights. Keep that working.
- **The WinSCP layer is not changed.** The owner set this on 2026-12-30. The work in hand is this installer, how it unpacks the skeleton, and the Cygwin environment an install ends with. On top of that environment the skeleton has WinSCP custom commands and the scripts they run, which drive lftp and the ssh tools for the user. They must keep working as they do today. The skeleton's `AGENTS.md` lists the files and gives the rule in full: do not edit them unless the owner agrees to that change by name, and do not change anything they read from the environment without first finding out what they read.

## 3. Commands

```powershell
pwsh tests/Test-Install.ps1 -CorePath ../LFTP4WIN-CORE         # a real install into a temp folder
pwsh tests/Test-Install.ps1 -CorePath ../LFTP4WIN-CORE -Keep   # the same, keeping the install to look at
pwsh tests/Test-Compat.ps1 -CorePath ../LFTP4WIN-CORE          # an older install, updated to the skeleton on disk
pwsh tests/Test-Features.ps1                                   # what the installer does, with a stand-in for Cygwin's setup
pwsh tests/Test-Download.ps1                                   # bad downloads are refused; needs the internet
```

**One install at a time.** `Test-Install.ps1` and `Test-Compat.ps1` make a real install. Never start a second one, or the `install` or `compat` gate of the other repository, while one is running: run the two repositories' gates one after the other. The tests hold a lock for this, so a second one waits for the first and then runs (`-LockTimeoutMinutes`, 60 by default; exit code 3 when it gives up). `tests/Test-Lock.ps1` checks the lock.

The tests need the skeleton checked out beside this repository, and a connection to download Cygwin. A Cygwin setup window opens while each runs, for about five minutes. `-CorePath` takes the skeleton's tracked files as they are on disk, so a new file there must be added with `git add` to be included.

`.github/workflows/test-install.yml` runs the same tests, each on a Windows runner of its own. The skeleton's workflow runs the two real installs. Each takes the other repository's branch of the same name when there is one, else `master`.

### Verification gates

```powershell
pwsh tools/dev/verify.ps1             # every gate
pwsh tools/dev/verify.ps1 actions     # any subset, while iterating
```

Gates are listed in `tools/dev/gates.json`: `install` and `compat` run the two real installs, one after the other, `features` and `download` run the two quick tests of the installer, `lock` checks that two installs cannot run at once, `outside` checks `tests/Outside.ps1`, which tells the install test what changed outside the install folder, and `actions`, which checks GitHub Actions, is always added. The script runs them in parallel, prints one `PASS`/`FAIL` line each with the end of any failing log, and writes full logs to `.verify/<gate>.log`.

**Output discipline:** never stream raw build output into an agent's context. Search the log instead.

## 4. Handoff between agents (Gemini and Claude)

Gemini reads this file through `.gemini/settings.json`. Claude Code reads it through `CLAUDE.md`, which also loads `STATUS.md`. Both get the same MCP servers (`.mcp.json` and `.gemini/settings.json`; change them together).

- **At session start:** read `docs/dev/STATUS.md` for the item in hand, its phase, the decisions made for it and the last verification.
- **On every commit of an item:**
  1. Run the gates. Check `git status` for unintended changes.
  2. Update `STATUS.md`: the item, its phase, one-line gate result, what comes next. Keep it short, because it loads into every session.
  3. When the item is finished, tick it in the backlog.
  4. Commit as `userdocs`.

### How work is done: feature-dev

Every item of `docs/dev/BACKLOG.md` goes through the seven phases of the `feature-dev` plugin, in order: discovery, exploration of the code, questions to the owner, architecture, implementation, review, summary. Claude Code runs it with `/feature-dev:feature-dev`. An agent without the plugin follows the same phases by hand.

- **The owner's word is needed four times:** to start an item, to choose the approach at the end of phase 4, to begin implementation in phase 5, and to decide what happens to the findings of phase 6. Stop and ask at each. An earlier yes does not carry over to the next.
- **The plugin's agents only read.** The session that runs the item writes the code, runs the gates and commits, under the rules in section 2.
- **Do not ask again what is already decided.** A backlog item names the sections of the approved design that settle it.
- **Do not use the superpowers skills here** (brainstorming, writing plans, subagent-driven development), whether or not that plugin is installed.
