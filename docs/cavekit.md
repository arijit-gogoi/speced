# Where cavekit went

This table gives every part of cavekit 4.1.0 its place in speced. "PRIME" is `.beads/PRIME.md`.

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
| `grill` | `ck-grill` |
| `spec` (new, from code, amend) | `ck-spec` |
| `spec` with `bug:`, and `backprop` | `ck-backprop` |
| `research` | `ck-spike` |
| `review` | `ck-review` |
| `build` | `ck-build` |
| `check` | `ck-check` |
| `deepen` | `ck-deepen` |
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
| `spec` is the only general editor | `ck-spec` |
| Show a diff and write after the user agrees | PRIME, and a gate in `ck-spec` |
| Remove the oldest bugs when the file is over 500 lines | Not needed, because nobody loads the whole spec |
| Fit the process to the change | "Which formula to run" in PRIME |
| The user approves the plan | Human gate in `ck-build` |
| A named test for each invariant, which fails first | `ck-build`, and the acceptance criteria of the invariant |
| A task is done only when its tests pass | Proof gate in `ck-build` |
| The full test suite passes at the end | The step `prove` of `ck-build` |
| `build --next`, `build --all` | `bd ready --exclude-type epic` gives the order. Each task gets its own run of `ck-build`. |
| A failed test goes to `backprop`, never a blind retry | `ck-build` hands over to `ck-backprop` |
| Every bug is recorded, with an invariant if possible | `ck-backprop` |
| Every finding has a source, or is marked | PRIME and `ck-spike` |
| `research` hands its rows to `spec` | Changed: `ck-spike` writes its own findings, because a new finding changes no existing rule. Anything else goes to `ck-spec`. |
| Review findings need evidence and end in GO or NO-GO | `ck-review`, with a gate on each affected task |
| `check` writes nothing | `ck-check` |
| One commit per task, which names the task and its invariants | `ck-build` |
| One commit for a bug, its invariant, the test and the fix | `ck-backprop`. The spec part is in Beads, so the commit names the items. |
| No sub-agents, except to gather sources for research | The formulas run in the main session. `ck-spike` keeps the exception. |
| No dashboards or extra programs | speced adds no program. `bd list` shows the state. |
