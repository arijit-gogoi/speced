# SPEC

## §G GOAL
speced, short for specification editor, maps every feature, concept and idea of cavekit into Beads (`bd`), so that a project needs no `SPEC.md` and no cavekit plugin.

## §C CONSTRAINTS
- This goal replaces the earlier one, which was to build a Rust tool called `spc`. The spec of `spc` is kept in `docs/spc.md`, and its code stays in this repo until it is committed and then removed.
- speced consists of Beads settings, formulas and a `PRIME.md`. It adds no program of its own. A small script is allowed only when a trial shows that a formula is not enough.
- "Every" means all of cavekit 4.1.0: the seven sections, the nine skills, the rules in `FORMAT.md` and the loop that turns bugs into invariants.
- Beads is the only source of truth for a project that uses speced. Whatever a task must obey is an item in Beads. A file in `docs/` only explains why.
- Spec text is plain English in short, full sentences. Cavekit's symbols and clipped grammar are not used.
- Formulas hold the steps and the judgment. Beads holds the data.
- A spike is a question and is work. A finding is its answer and stays. `finding` replaces cavekit's research section.
- The amount of process fits the size of the change. A small fix needs only `ck-build`.
- speced is done when all three hold: its own spec lives in Beads and `SPEC.md` is gone; every cavekit skill has a formula, or a rule in `PRIME.md`, that has been used on a real change; `joeff` is in daily use on a spec moved from its `SPEC.md`.
- `SPEC.md` is not removed from a project until its Beads data has a copy on another machine or a git remote.
- Until `SPEC.md` is moved into Beads, §T stays empty and Beads holds the tasks.

## §I INTERFACES
- kind: `goal`, `constraint`, `interface`, `finding` and `invariant` are custom types, set with `bd config set types.custom`. They have the status `pinned`, which keeps them out of `bd ready`.
- kind: `epic`, `task`, `bug` and `spike` are built into Beads. They are open until closed.
- id: an item is named `<prefix>-<letter><number>`, such as `joeff-v12`. The letters are g for goal, c for constraint, i for interface, f for finding, v for invariant, e for epic, t for task, b for bug and s for spike.
- link: a task or an epic `validates` an invariant, and `tracks` an interface or a finding.
- link: a bug `validates` the invariant that catches it.
- link: a finding is `discovered-from` its spike. A spike `blocks` the tasks that wait for its answer.
- link: an epic is the parent of its tasks, bugs and spikes.
- field: the acceptance criteria of an invariant name the tests that prove it. A finding gives its source in its description.
- field: `--spec-id` points to a file with background, such as `docs/auth.md#expiry`. It never replaces a link.
- slice: `bd show <task> --json` prints the task and the full text of everything it links to, which includes its epic. The goal, and the items that the epic links to, each take another call.
- formula: `ck-grill`, `ck-spec`, `ck-spike`, `ck-review`, `ck-build`, `ck-check`, `ck-backprop` and `ck-deepen`.
- file: `.beads/formulas/` holds the formulas in this repo. `~/.beads/formulas/` makes them available to every project.
- file: `docs/cavekit.md` gives every part of cavekit its place.
- file: `.beads/PRIME.md` holds the kinds, the links, the writing style, which formula may write what, and which formula to run for which request. `bd prime` prints it at the start of a session.

## §R RESEARCH
id|topic|finding|src
R2|cavekit format|Sections are G, C, I, R, V, T and B. R, T and B are pipe tables, and a literal pipe in a cell is escaped.|cavekit 4.1.0 `FORMAT.md`
R5|Beads types and links|Custom types work. Custom link types are refused. Beads refuses a link to an item that does not exist and a cycle of blocking tasks, but it does not check which kinds a link joins.|local run with bd 1.3.4 on 2026-12-09
R6|Beads slice|`bd show <task> --json` includes the full text of linked items. The plain text output shows only their titles.|local run with bd 1.3.4 on 2026-12-09
R7|Beads gates|A gate that blocks a task hides it from `bd ready` and makes `bd close` refuse. `--force` overrides it, and anyone can resolve the gate.|local run with bd 1.3.4 on 2026-12-09
R8|Beads formulas|A formula makes ordered steps and can hold a human gate. Run as a wisp, its steps stay out of `bd list` and `bd ready`.|local run with bd 1.3.4 on 2026-12-09
R9|Beads sync|`bd dolt push` to a git remote, then `bd bootstrap` in a second clone, restored items, links and custom types. `bd import` of an export works only after `types.custom` is set.|local run with bd 1.3.4 on 2026-12-09
R10|Beads IDs and replacement|`bd create --id` refuses an ID that exists. After `bd supersede`, other items still link to the old, closed item.|local run with bd 1.3.4 on 2026-12-09
R11|`--spec-id`|It holds one value, is not checked against the files, and can be filtered with `bd list --spec`.|local run with bd 1.3.4 on 2026-12-09
R12|Beads search|`bd search` matches titles and IDs. `bd query "description=<text>"` finds text in descriptions. `bd sql` does not work in embedded mode.|local run with bd 1.3.4 on 2026-12-09
R13|Beads pinned items|`bd close` refuses a pinned item without `--force`, but `bd update` and `bd supersede` work on it. `bd create` refuses `--id` together with `--parent`, and accepts `--deps parent-child:<epic>` instead.|local run with bd 1.3.4 on 2026-12-09
R14|Beads gates in formulas|A step with `type = "gate"` and `needs` takes its turn in the order of steps, and later steps refuse to close while it is open. A `[steps.gate]` table instead makes a separate gate that is shown as ready from the start. `bd close` respects the order of steps, but `bd gate resolve` does not.|local run with bd 1.3.4 on 2026-12-09
R15|Beads slice of an epic|`bd show <task> --json` includes the acceptance criteria of linked items, but not the items that its epic links to.|local run with bd 1.3.4 on 2026-12-09
R16|Beads claim|`bd update --claim` works on a task that a gate or another task blocks.|local run with bd 1.3.4 on 2026-12-09

## §V INVARIANTS
V1 to V31 belong to `spc` and are in `docs/spc.md`. Their numbers are not used again.

V32: Every section, skill and rule of cavekit 4.1.0 has a named place in Beads, a formula or `PRIME.md`.
V33: A task's slice gives the full text of every item the task cites, of its epic and of what blocks it, and no other item.
V34: Goals, constraints, interfaces, findings and invariants never appear in `bd ready`.
V35: `ck-build` puts a proof gate on a task after claiming it. The gate is resolved only after each test named by the cited invariants was seen to run and pass, and its reason names the tests and the commit. If the task is given back unfinished, the reason says that it is not proven. A gate made earlier would hide the task from `bd ready`.
V36: A NO-GO from `ck-review` leaves a gate on every task it affects.
V37: When an invariant, interface or finding is replaced, `ck-spec` moves every link from open work to the new item.
V38: `ck-check` changes nothing. It reports links between the wrong kinds, open work that cites a closed item, invariants that name no test, findings with no source, and `--spec-id` values whose file is missing.
V39: Every bug is recorded, and `ck-backprop` either links it to an invariant that catches it or records why none is needed.
V40: `ck-build` changes only tasks, gates and code. Any change to the rest of the spec goes through `ck-spec`.
V41: A new item takes the number after the highest one its kind has ever had, counting closed items.

## §T TASKS
id|status|task|cites

## §B BUGS
id|date|cause|fix
