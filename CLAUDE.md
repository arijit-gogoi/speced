# Project Instructions for AI Agents

The spec and the tasks of this project live in Beads (`bd`). `bd prime` prints how to work with
them, and a hook runs it at the start of each Claude Code session.

## Project

speced gives an agent the goal, the limits and the testable rules of a project from Beads, and
prescribes no step that a capable model does not need. It consists of `.beads/PRIME.md`, the formulas
in `.beads/formulas/`, three Nushell scripts in `.beads/scripts/` and a few Beads settings.
`speced-install` copies these files into other projects, so a change here reaches them with their
next update. `docs/setup.md` says how to add speced to a project. speced began as cavekit mapped
into Beads, and `docs/cavekit.md` lists where each part of cavekit went.

- The spec of this repo lives in Beads. Read the goal with `bd list --type goal --status pinned`, and
  what a task must obey with `bd show <task> --json`.
- `bd formula list` shows the formulas. `speced-e4z.8` tries them together on a real change.
  In a formula, keep lines under 75 characters and code blocks under 55, because `bd show` wraps them.
- Write spec text in plain English, without cavekit's symbols.
- Try every `bd` command in a scratch repo before a formula or `PRIME.md` relies on it.
- Agents may commit and push finished work in this repo. Push code with `git push` and Beads data with
  `bd dolt push`. The remote is a public GitHub repo, so both are published.
- Before `bd dolt push`, put `C:\Users\hp\scoop\apps\git\current\ucrt64\bin` first on PATH. Dolt starts git
  detached, and the scoop shim for git then opens a console window for each git call.
- `docs/spc.md` describes `spc`, an earlier plan for a Rust tool. Its code is in git history before
  the commit that removed it.
