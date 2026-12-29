# Archive: the superpowers workflow

Archived on 2026-12-29, when the owner replaced the superpowers workflow with the `feature-dev` plugin. Nothing here is followed any more. Paths written inside these files are as they were, so `docs/superpowers/...` in them now means this folder.

| File | What it was | What it is now |
| :--- | :--- | :--- |
| `specs/2026-12-28-install-isolation-design.md` | The design for keeping an install to its folder. The owner approved it on 2026-12-28. | **Still the requirement** for milestone 1 of `docs/dev/BACKLOG.md`. Its decisions stand. |
| `plans/2026-12-28-install-isolation.md` | The eight-task build plan written from the design. No task was started. | Not followed. Each backlog item names the task that covered the same ground, as one proposal for feature-dev's phase 4. |
| `STATUS.md` | The handoff ledger as it stood at the archive. | Replaced by `docs/dev/STATUS.md`. |
| `agents/lftp4win-implementer.md`, `agents/lftp4win-reviewer.md` | The agents that built and reviewed one plan task each. They were in `.claude/agents/`. | Not loaded. feature-dev brings its own agents, and the main session writes the code. |

Changed in place, not moved, so the earlier text is in Git history at commit `a53f1aa`:

- `AGENTS.md` and `CLAUDE.md`
- `.agents/skills/lftp4win-dev-workflow/SKILL.md`
- `tools/dev/verify.ps1` and `.gitignore`: gate logs moved from `.superpowers/verify/` to `.verify/`

Kept as they were, because they do not belong to superpowers: the owner-only Git hooks, the gates, the GitHub Actions check and the install tests.
