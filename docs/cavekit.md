# Where cavekit went

This table gives every part of cavekit 4.1.0 its place in speced. "PRIME" is `.beads/PRIME.md`.
The formulas start with `se-`, for "spec editor". They began as copies of cavekit's skills and no
longer follow them.

## Sections of `SPEC.md`

| Cavekit | speced |
|---|---|
| §G goal | `goal` items |
| §C constraints | `constraint` items |
| §C bullets marked `?` (open questions) | `spike` items |
| §I interfaces | `interface` items |
| §R research | `finding` items, each with its source. The question behind one is a `spike`. |
| §V invariants | `invariant` items, with their tests in the acceptance criteria |
| §T tasks | `task` items, grouped by `epic` |
| §T status `.`, `~`, `x` | open, in progress, closed |
| §T cites | `validates` and `tracks` links |
| §B bugs | `bug` items |
| §B fix column | `validates` link from the bug to the invariant |

## Skills

| Cavekit | speced |
|---|---|
| `grill` | The step `interview` of `se-spec` |
| `spec` (new, from code, amend) | `se-spec` |
| `spec` with `bug:`, and `backprop` | `se-review` with `subject=bug` |
| `research` | `se-spike` |
| `review` | `se-review` with `subject=plan` |
| `build` | `se-build` |
| `check` | `speced-lint` for the structure and the named tests, and `se-review` with `subject=code` for the rest |
| `deepen` | `se-review` with `subject=module` |
| `caveman` | "Writing" in PRIME. The symbols and clipped grammar are dropped on purpose. |
| `/ck:` commands | "Which formula to run" in PRIME |

## Rules

| Cavekit | speced |
|---|---|
| One file that survives a lost context | The Beads database, with PRIME printed at the start of each session |
| Read the whole spec each time | Replaced: read the goal and the slice of one task |
| Fixed sections, in a fixed order | The kinds |
| Addresses such as `§V.2` | IDs such as `joeff-v2` |
| Numbers are never reused | "Add and change items" in PRIME |
| Escaped pipes in table cells | Not needed |
| Each command writes only its own sections | "Which formula to run" in PRIME |
| `spec` is the only general editor | `se-spec` |
| Show a diff and write after the user agrees | PRIME, and a gate in `se-spec`. Changed: only a change to a goal or constraint, a change to the text of an existing invariant, and a removed interface wait for the user. Agents add, change, merge and deepen interfaces, and write new invariants and bugs, without asking. Before a removal, `speced-view --graph` draws what links to the interface. |
| Remove the oldest bugs when the file is over 500 lines | Not needed, because nobody loads the whole spec |
| Fit the process to the change | "Which formula to run" in PRIME |
| The user approves the plan | Human gate in `se-build` |
| A named test for each invariant, which fails first | `se-build`, and the acceptance criteria of the invariant. Changed: an invariant that only judgment can check says `manual:` and who checks it. |
| A task is done only when its tests pass | Proof gate in `se-build` |
| The full test suite passes at the end | The step `prove` of `se-build` |
| `build --next`, `build --all` | `bd ready --exclude-type epic` gives the order. Each task gets its own run of `se-build`. |
| A failed test goes to `backprop`, never a blind retry | `se-build` hands over to `se-review` with `subject=bug` |
| Every bug is recorded, with an invariant if possible | `se-review` with `subject=bug` |
| Every finding has a source, or is marked | PRIME and `se-spike` |
| `research` hands its rows to `spec` | Changed: `se-spike` writes its own findings, because a new finding changes no existing rule. Anything else goes to `se-spec`. |
| Review findings need evidence and end in GO or NO-GO | `se-review`, with a gate or a decision labelled `risk` on each affected task |
| `check` writes nothing | `speced-lint`. Changed: `se-review` with `subject=code` records what it finds as bugs, tasks and invariants. |
| One commit per task, which names the task and its invariants | `se-build` |
| One commit for a bug, its invariant, the test and the fix | `se-review` with `subject=bug`. The spec part is in Beads, so the commit names the items. |
| No sub-agents, except to gather sources for research | The formulas run in the main session. `se-spike` keeps the exception. |
| No dashboards or extra programs | Changed: three small Nushell scripts in `.beads/scripts/`. `speced-lint` checks the rules, `speced-view` prints the spec on demand, and `speced-install` copies speced into a project. `bd list` shows the state. |
