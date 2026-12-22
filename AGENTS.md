# Agent instructions

Read [CLAUDE.md](CLAUDE.md) in full before changing this repository. It is the project instruction file (stack, commands, layout, and rules). This file only points at it.

Ponytail is declared for Claude Code in `.claude/settings.json`.

## Model routing and session hygiene

- The orchestrator (opus) plans, delegates and reviews. It does not edit code directly.
- Every Task/subagent spawn sets an explicit model. Never inherit.
  - haiku: read-only work (search, grep, file reading, log and CI triage, summaries).
  - sonnet: writing code, tests and docs, normal PR work.
  - opus: only when the issue is labeled `needs-opus`, or after a sonnet attempt failed twice.
- Mechanical edits (renames, string or format sweeps, boilerplate) go to aider/qwen when it is available.
- One issue per session, in its own git worktree (`git worktree add ../<repo>-<issue> -b issue-<n>`). Start a fresh session for the next issue instead of continuing a long one.
- Standing rules: merge only on green CI and an independent review (see "Review, merge and owner-only actions" in `CLAUDE.md`), and always work in your own worktree. They live here, so prompts don't need to repeat them.
