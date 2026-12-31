@AGENTS.md

## Current handoff state
@docs/dev/STATUS.md

## Workflow: feature-dev

All work runs through the `feature-dev` plugin: `/feature-dev:feature-dev <backlog item>`, one item of `docs/dev/BACKLOG.md` at a time, in order. The owner set this on 2026-12-29. `AGENTS.md` section 4 has the rules that hold for every agent; these are for Claude Code.

- **Start nothing until the owner says so.** Reading the code to answer a question is not starting an item.
- Give the plugin the backlog item's text as its feature description, with the paths of the design sections and the archived plan task that the item names.
- Phase 3 asks only what the item's "Already decided" line leaves open. If nothing is open, say so and go on to phase 4.
- Phase 4 puts the archived plan task beside the architects' proposals.
- Phase 5 is done by the main session, test first, under `AGENTS.md`. Run `pwsh tools/dev/verify.ps1` before each commit, one repository after the other.
- Phase 6 reviewers cannot run anything. Give each the diff as a file path, and run the gates yourself.
- Where the plugin says TodoWrite, use the session's own task list.
- After phases 3, 4 and 6, write the owner's decisions into the ledger before going on.
- Use `/clear` between items; the ledger and the backlog hold the state.

## Model and effort routing

The main session runs on Opus at medium effort (`.claude/settings.json`) and writes the code. **Nothing runs on Fable: not the session, and not a subagent.** The owner set this on 2026-12-31, in place of the Fable-only rule of 2026-12-28. Start each agent at the cheapest row that fits, and go up only on evidence. This table is the instruction to pass `model` and `effort` on every Agent call: the plugin's own agent files name a model, and the one you pass replaces it, so never leave it out.

| Work | Agent | Model / effort |
| :--- | :--- | :--- |
| Verification gates | none: run `pwsh tools/dev/verify.ps1` | no model |
| Writing code, tests and commits (phase 5) | none: the main session | session |
| One small edit or lookup you already have the context for | none: do it inline | session |
| Finding code across many files | `Explore` | haiku / medium |
| Exploring the code (phase 2) | `feature-dev:code-explorer`, two or three at once | sonnet / medium |
| Proposing an architecture (phase 4) | `feature-dev:code-architect`, two or three at once | sonnet / medium |
| Reviewing the change (phase 6) | `feature-dev:code-reviewer`, three at once | sonnet / high |
| Reviewing a small fix again | one `feature-dev:code-reviewer` | sonnet / medium |
| Reviewing a change to the generated files (the `Get-...Text` functions of the installer, and `tests/golden/`), anything that downloads or runs a program, or anything that deletes files or registry values | `feature-dev:code-reviewer`, three at once | opus / high |
| The last review of a milestone | `feature-dev:code-reviewer`, three at once | opus / high |
| Anything else, such as reading a web page | whichever agent fits | sonnet / medium |

- **Go up one step at a time** (haiku / medium, sonnet / medium, sonnet / high, opus / medium, opus / high), after the same gate fails twice or a review finds the same fault twice. Do not try the same step again with the same information: give the next agent more of it, or a narrower question. Go back to the table's row for the next piece of work.
- `xhigh`, `max` and `fable` need the owner's request.
- Start a fresh agent for each review of a fix, and give it the findings and the diff as file paths.
- Pass file paths, not pasted content.