---
name: lftp4win-dev-workflow
description: Verification gates, userdocs-only Git authorship and the STATUS.md handoff procedure for LFTP4WIN installer. Use whenever building, testing, committing or handing off work in this repository.
---

# LFTP4WIN installer development and handoff workflow

Follow this on every task so Gemini and Claude sessions stay in step.

## 1. Session start

1. Read `docs/superpowers/STATUS.md`: active branch, active plan, last finished task, next task.
2. Read the current task in the active plan, and the rules in `AGENTS.md`.

## 2. Verify

```powershell
pwsh tools/dev/verify.ps1 <gate>      # while iterating
pwsh tools/dev/verify.ps1             # every gate, before finishing a task
```

On `FAIL`, search the named log in `.superpowers/verify/`.

## 3. Working tree

1. Inspect `git status` and `git diff`: no build artefacts, no unrelated changes, no private source material.
2. Text files use LF.

## 4. Handoff

1. Tick the finished checkboxes in the active plan.
2. Update `docs/superpowers/STATUS.md`: finished task, one-line gate result, exact next task.

## 5. Commit as userdocs

```powershell
git var GIT_AUTHOR_IDENT              # must show userdocs <16525024+userdocs@users.noreply.github.com>
git add -- <paths>
git commit -m "<conventional commit message>"
```

If the identity is wrong or a hook blocks the commit, stop and tell the user. Do not push: see `AGENTS.md` section 2.
