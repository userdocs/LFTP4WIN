@AGENTS.md

## Current handoff state
@docs/superpowers/STATUS.md

## Model and effort routing

The main session orchestrates at medium effort (`.claude/settings.json`). **Every subagent runs on Fable at medium effort, and on no other model.** The owner set this on 2026-12-28. Pass `model: fable` and `effort: medium` on every Agent call, whatever the agent type and whatever a skill template or an agent's own description says.

| Work | Agent | Model / effort |
| :--- | :--- | :--- |
| Verification gates | none: run `pwsh tools/dev/verify.ps1` | no model |
| One small edit or lookup you already have context for | none: do it inline | session |
| Locate code across many files | `Explore` | fable / medium |
| Implement one task or fix round | `lftp4win-implementer` | fable / medium |
| Review a task, a fix round or a milestone | `lftp4win-reviewer` | fable / medium |
| Anything else, such as reading a web page | whichever agent fits | fable / medium |

- **Do not escalate by changing the model or the effort.** After BLOCKED, the same gate failing twice, or a third fix round, stop retrying: give the next agent more information or a narrower task, or ask the owner.
- **Start a fresh agent for every fix round and re-review.** Write the findings to a fix brief and pass its path plus the report and diff paths. Resume an agent only to answer its question or for a quick correction within 5 minutes: a resumed agent reloads its whole history.
- Split a task whose brief creates more than about ten public methods into sequential dispatches that each commit; review the combined diff once.
- Pass file paths, not pasted content. Use `/clear` between milestones; the ledger and `STATUS.md` hold the state.
