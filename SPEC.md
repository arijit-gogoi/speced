# SPEC

## §G GOAL
`spc` stores a project's spec in SQLite and gives an agent exactly the slice it needs for the current task, rejecting any write that breaks the spec's structure.

## §C CONSTRAINTS
- The project is called speced, short for specification editor, and that is all it is. The binary is called `spc`. It is written in Rust and stores data in SQLite.
- Priorities, in order: small context slices, integrity, task graph, history and search.
- v1 is done when all three hold: speced's own spec and tasks live in `spc` and an agent completes a real task without `SPEC.md` or `bd`; every `/ck:*` command has a working `spc` version; `joeff` is in daily use on a spec imported from its `SPEC.md`.
- v1 must also pass four checks: a slice holds a task and what it cites, and nothing unrelated (V1); bad writes are rejected with a fix (V2, V3, V4, V5); two agents never claim the same task (V6); all past bugs are searchable and every item shows its changes (V7).
- The database is the only source of truth. The export is a generated file that git tracks. Nobody edits it by hand, and agents do not read it.
- The database is local and git ignores it. All worktrees of a clone share one database, so it lives in the `.speced/` folder of the main checkout.
- The spec belongs to the project, not to a branch. A task finished on one branch is done on all of them.
- Item kinds are fixed: goal, constraint, interface, research, invariant, epic, task, bug. Kinds and links may change in later versions, so schema migrations exist from the first release.
- Link types are fixed: epic contains task or bug; epic cites invariant, research or interface; task cites invariant, interface, constraint or research; task blocks task; task is parent of task; bug is caught by invariant; bug is found in task; invariant is proven by test; item replaces item.
- Spec text is plain English in short, full sentences. Cavekit's symbols and clipped grammar are not used.
- The CLI holds data and rules. Skills hold judgment and call the CLI. `spc` never calls an AI model.
- Out of scope for v1: remote sync, servers, team accounts, an MCP server, custom item kinds, and search across projects.
- Agents may freely add epics, tasks, bugs, research and new invariants. A change to or removal of the goal, a constraint, an interface, an existing invariant or its test link is put in front of the user through `spc skim`.
- `spc skim` is not a hard gate by default, and agents may run it. The words "approve" and "review" are not used for it.
- Until `spc` hosts itself, Beads is the only task list for this repo. §T stays empty, and each Beads issue names the § items it cites.
- By default, a change to an agreed item takes effect at once and is marked as not skimmed. With `gate = "hard"` in the config, the old version stays in force until the change is skimmed.
- A task gets a summary of its epic, not the full text of what the epic cites. Closing a task proves only what the task cites. Closing an epic proves everything the epic cites.
- The config names one runner per test tool, so a project can use several. `spc` has no built-in knowledge of how any test tool reports results.
- `rusqlite` with the `bundled` feature opens SQLite. Full-text search uses FTS5.

## §I INTERFACES
- cmd: `spc init` creates `.speced/` in the repo.
- cmd: `spc import <file>` loads a cavekit `SPEC.md` or an `spc` export. `--renumber` resolves number clashes.
- cmd: `spc export` writes the export file.
- cmd: `spc prime` prints a short session summary: the goal, work in progress, ready tasks and the main commands. A session-start hook runs it.
- cmd: `spc add <kind> "<text>"` adds an item with a short name.
- cmd: `spc edit <item> "<text>"` changes an item and keeps the old version.
- cmd: `spc link <item> <link type> <item>` adds a checked link.
- cmd: `spc ready` lists unblocked tasks that nobody has claimed.
- cmd: `spc claim <task>` takes a task.
- cmd: `spc slice <task>` prints the task, everything it cites, the goal, all global constraints and a summary of its epic.
- cmd: `spc done <task>` runs the tests for the cited invariants, then closes the task. `--unverified "<reason>"` closes it without proof.
- cmd: `spc done <epic>` runs the tests for every invariant the epic cites, then closes the epic.
- cmd: `spc verify --all` runs the full test suite. The build skill calls it at the end of each session.
- cmd: `spc skim short` lists changes that are not skimmed, one per line, and leaves them unmarked.
- cmd: `spc skim full` shows each change before and after, then marks it as skimmed. With the hard gate on, it asks for a typed confirmation first.
- cmd: `spc search "<text>"` searches all items, including replaced ones.
- cmd: `spc history <item>` shows how an item changed.
- cmd: `spc check` reports structural problems, invariants with no test, and tasks closed with `--unverified`.
- cmd: `spc sql "<query>"` runs a read-only query.
- output: compact text by default. Every command accepts `--json`.
- id: each item has a permanent random ID such as `k7f2`, shown as the shortest unique prefix, and a label such as `T12-token-expiry` made of kind, number and name.
- id: commands accept the random ID, `T12`, `token-expiry` or `T12-token-expiry`. Commit messages carry both forms: `T12-token-expiry (k7f2)`.
- file: `.speced/` holds the database, the export and the config. Git tracks the export and the config.
- config: each `[runner.<name>]` table has `test`, `passed` and `all`. For cargo: `test = ["cargo", "test", "{test}", "--", "--exact"]`, `passed = '^test {test} .*ok$'` and `all = ["cargo", "test"]`.
- config: `test` and `all` are argument lists that `spc` starts without a shell. `passed` is a regular expression matched against each output line, with the test name inserted as literal text.
- config: `spc init` writes the cargo runner when it finds a `Cargo.toml`.
- id: a recorded test is written `<runner>:<test>`, such as `cargo:tests::it_works`. The runner may be left out when the config has only one.
- config: `gate = "hard"` turns on the hard gate for `spc skim`. It is off by default.
- skills: `/spc:grill`, `/spc:spec`, `/spc:research`, `/spc:review`, `/spc:build`, `/spc:check` and `/spc:deepen`.

## §R RESEARCH
id|topic|finding|src
R1|cargo test by name|`cargo test <name> -- --exact` exits 0 when no test matches. `--exact` needs the full path, such as `tests::it_works`; `it_works` alone runs 0 tests.|local run with cargo 1.100.0 on 2026-12-08
R2|cavekit format|Sections are G, C, I, R, V, T and B. R, T and B are pipe tables, and a literal pipe in a cell is escaped.|cavekit 4.1.0 `FORMAT.md`
R3|rusqlite on Windows|`rusqlite` 0.43.0 with `bundled` builds without extra setup and includes SQLite 3.54.1 with FTS5. A read-only connection refuses writes. With 8 processes claiming one row in immediate transactions, exactly one won in each of 20 rounds.|local run on 2026-12-08
R4|turso|Not chosen. It has no FTS5, and its own full-text search and multi-process access are listed as experimental.|github.com/tursodatabase/turso README and COMPAT.md

## §V INVARIANTS
V1: A slice contains the task, every item it cites, the goal and all global constraints in full. If the task is in an epic, the slice adds the epic's title and one line, with its ID, for each other item the epic cites. It contains nothing else.
V2: A link to an item that does not exist, or between kinds the link type does not allow, is rejected.
V3: Random IDs never change. New items never reuse a number within a kind, even after removal. Names are unique within a kind.
V4: An illegal status change or a cycle of blocking tasks is rejected.
V5: Every rejected write leaves the database unchanged and prints an error that says how to fix the call.
V6: When several processes claim the same task at the same time, exactly one succeeds. This holds across worktrees.
V7: Edits, removals and replacements keep every earlier version, and search and history can find them.
V8: Links and the export refer to items by random ID, so renumbering never breaks a link.
V9: When a label's number and name point to different items, `spc` reports the mismatch and suggests the right item. It never silently opens the wrong one.
V10: A renamed item can still be found by its old name.
V11: Exporting the same data always gives the same bytes, with one item per line in a fixed order. Importing an export into an empty database and exporting again gives the same file.
V12: Import never deletes an item because it is missing from the file.
V13: Import takes the newer version of an item that changed on one side only. It stops, with nothing applied, when one label or name belongs to two items, or when both sides changed the same item.
V14: `--renumber` gives the incoming item the next free number. When both sides changed an item, the version the user does not keep stays in history.
V15: Writes are refused while the export holds changes the database has never seen. An export that is only behind does not block writes.
V16: `spc done` closes a task or an epic only if every cited invariant names at least one test, and each of those tests is seen to run and pass. A test passes only if its command exits 0 and an output line matches the `passed` pattern.
V17: `spc done` records the test result and the commit. `--unverified` requires a reason, which is recorded.
V18: `spc` runs a runner command from the config only after the user has approved it once in that clone, and asks again when the command changes.
V19: `spc sql` cannot change the database.
V20: Every change to or removal of an agreed item is listed by `spc skim` until `spc skim full` marks it.
V21: With the hard gate on, slices and proofs use the old version of an item until its change is skimmed.
V22: An epic closes only when every task and bug it contains is closed.

## §T TASKS
id|status|task|cites

## §B BUGS
id|date|cause|fix
