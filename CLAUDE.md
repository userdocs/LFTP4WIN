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

## Model and effort

The main session orchestrates at medium effort (`.claude/settings.json`). **Every subagent runs on Fable at medium effort, and on no other model.** The owner set this on 2026-12-28. Pass `model: fable` and `effort: medium` on every Agent call. The plugin's own agent files name another model: the `model` you pass replaces it, so never leave it out.

| Work | Agent | Model / effort |
| :--- | :--- | :--- |
| Verification gates | none: run `pwsh tools/dev/verify.ps1` | no model |
| Writing code, tests and commits (phase 5) | none: the main session | session |
| Exploring the code (phase 2) | `feature-dev:code-explorer`, two or three at once | fable / medium |
| Proposing an architecture (phase 4) | `feature-dev:code-architect`, two or three at once | fable / medium |
| Reviewing the change (phase 6) | `feature-dev:code-reviewer`, three at once | fable / medium |
| Anything else, such as reading a web page | whichever agent fits | fable / medium |

- **Do not escalate by changing the model or the effort.** After the same gate fails twice, or a review finds the same fault twice, stop: give the next agent more information or a narrower question, or ask the owner.
- Pass file paths, not pasted content.
