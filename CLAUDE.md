# Project Instructions for AI Agents

This file provides instructions and context for AI coding agents working on this project.

<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:1105d646 -->
## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `bd prime` to see full workflow context and commands.

### Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work
bd close <id>         # Complete work
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or markdown TODO lists
- Run `bd prime` for detailed command reference and session close protocol
- Use `bd remember` for persistent knowledge — do NOT use MEMORY.md files

**Architecture in one line:** issues live in a local Dolt DB; sync uses `refs/dolt/data` on your git remote; `.beads/issues.jsonl` is a passive export. See https://github.com/gastownhall/beads/blob/main/docs/core-concepts/sync-concepts.md for details and anti-patterns.

## Agent Context Profiles

The managed Beads block is task-tracking guidance, not permission to override repository, user, or orchestrator instructions.

- **Conservative (default)**: Use `bd` for task tracking. Do not run git commits, git pushes, or Dolt remote sync unless explicitly asked. At handoff, report changed files, validation, and suggested next commands.
- **Minimal**: Keep tool instruction files as pointers to `bd prime`; use the same conservative git policy unless active instructions say otherwise.
- **Team-maintainer**: Only when the repository explicitly opts in, agents may close beads, run quality gates, commit, and push as part of session close. A current "do not commit" or "do not push" instruction still wins.

## Session Completion

This protocol applies when ending a Beads implementation workflow. It is subordinate to explicit user, repository, and orchestrator instructions.

1. **File issues for remaining work** - Create beads for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **Handle git/sync by active profile**:
   ```bash
   # Conservative/minimal/default: report status and proposed commands; wait for approval.
   git status

   # Team-maintainer opt-in only, unless current instructions forbid it:
   git pull --rebase
   git push
   git status
   ```
5. **Hand off** - Summarize changes, validation, issue status, and any blocked sync/commit/push step

**Critical rules:**
- Explicit user or orchestrator instructions override this Beads block.
- Do not commit or push without clear authority from the active profile or the current user request.
- If a required sync or push is blocked, stop and report the exact command and error.
<!-- END BEADS INTEGRATION -->



## Project

speced maps every part of cavekit into Beads, so that a project needs no `SPEC.md` and no cavekit
plugin. It consists of `.beads/PRIME.md`, the formulas in `.beads/formulas/`, two Nushell scripts in
`.beads/scripts/` and a few Beads settings.
`docs/cavekit.md` lists where each part of cavekit went, and `docs/setup.md` says how to add speced to a project.

- The spec of this repo lives in Beads. Read the goal with `bd list --type goal --status pinned`, and
  what a task must obey with `bd show <task> --json`.
- `bd formula list` shows the formulas. `speced-e4z.8` tries them together on a real change.
  In a formula, keep lines under 75 characters and code blocks under 55, because `bd show` wraps them.
- Write spec text in plain English, without cavekit's symbols.
- Try every `bd` command in a scratch repo before a formula or `PRIME.md` relies on it.
- Agents may commit and push finished work in this repo. Push code with `git push` and Beads data with
  `bd dolt push`. The remote is a private GitHub repo.
- Before `bd dolt push`, put `C:\Users\hp\scoop\apps\git\current\ucrt64\bin` first on PATH. Dolt starts git
  detached, and the scoop shim for git then opens a console window for each git call.
- `docs/spc.md` describes `spc`, an earlier plan for a Rust tool. Its code is in git history before
  the commit that removed it.
