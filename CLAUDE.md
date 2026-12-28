@AGENTS.md

## Current handoff state
@docs/superpowers/STATUS.md

## Model and effort routing

The main session orchestrates on Opus at medium effort (`.claude/settings.json`). Start each dispatch at the cheapest row that fits and escalate on evidence. This table is the explicit instruction to pass `model` and `effort` on Agent calls; it overrides model advice and `general-purpose` agent types in skill templates.

| Work | Agent | Model / effort |
| :--- | :--- | :--- |
| Verification gates | none: run `pwsh tools/dev/verify.ps1` | no model |
| One small edit or lookup you already have context for | none: do it inline | session |
| Locate code across many files | `Explore` | haiku / medium (default) |
| Transcription: brief contains the code, or a 1-2 file mechanical fix | `lftp4win-implementer` | haiku / high |
| Normal task: clear brief, several files | `lftp4win-implementer` | sonnet / medium (default) |
| Hard task: the update path for installs already in use, `cmd` quoting in the generated scripts, anything that changes what the two repositories expect of each other | `lftp4win-implementer` | sonnet / high |
| Task review | `lftp4win-reviewer` | sonnet / high (default) |
| Scoped re-review of a small fix | `lftp4win-reviewer` | sonnet / medium |
| Review touching a user's settings, keys or downloads during an update, downloaded files that get run, or the generated launchers | `lftp4win-reviewer` | opus / high |
| Final milestone review | `lftp4win-reviewer` | opus / high |

- **Escalate one step** (haiku/high → sonnet/medium → sonnet/high → opus/medium → opus/high) after BLOCKED, the same gate failing twice, or a third fix round. Do not retry the same tier with the same information. Return to the table's row for the next task.
- `xhigh`, `max` and `fable` need the user's request.
- **Start a fresh agent for every fix round and re-review.** Write the findings to a fix brief and pass its path plus the report and diff paths. Resume an agent only to answer its question or for a quick correction within 5 minutes: a resumed agent reloads its whole history.
- Split a task whose brief creates more than about ten public methods into sequential dispatches that each commit; review the combined diff once.
- Pass file paths, not pasted content. Use `/clear` between milestones; the ledger and `STATUS.md` hold the state.
