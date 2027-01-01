---
name: lftp4win-dev-workflow
description: Verification gates, userdocs-only Git authorship and the STATUS.md handoff procedure for LFTP4WIN installer. Use whenever building, testing, committing or handing off work in this repository.
---

# LFTP4WIN installer development and handoff workflow

Follow this on every backlog item so Gemini and Claude sessions stay in step.

## 1. Session start

1. Read `docs/dev/STATUS.md`: active branch, item in hand, its phase, what comes next.
2. Read the item in hand in `docs/dev/BACKLOG.md`, and the rules in `AGENTS.md`. Start nothing until the owner says so. Work goes through the `feature-dev` phases in `AGENTS.md` section 4.

## 2. Verify

Nothing is run on the owner's PC. Push `modernise` and read the run on GitHub, as `AGENTS.md` section 3 says.

## 3. Working tree

1. Inspect `git status` and `git diff`: no build artefacts, no unrelated changes, no private source material.
2. Text files use LF.

## 4. Handoff

1. When an item is finished, tick it in the backlog.
2. Update `docs/dev/STATUS.md`: the item, its phase, one-line gate result, exactly what comes next.

## 5. Commit as userdocs

```powershell
git var GIT_AUTHOR_IDENT              # must show userdocs <16525024+userdocs@users.noreply.github.com>
git add -- <paths>
git commit -m "<conventional commit message>"
```

If the identity is wrong or a hook blocks the commit, stop and tell the user. Push `modernise` only: see `AGENTS.md` section 2.
