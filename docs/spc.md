# SPEC

## §G GOAL
`spc` stores a project's spec in SQLite and gives an agent exactly the slice it needs for the current task, rejecting any write that breaks the spec's structure.

## §C CONSTRAINTS
- The project is called speced, short for specification editor, and that is all it is. The binary is called `spc`. It is written in Rust and stores data in SQLite.
- Priorities, in order: small context slices, integrity, task graph, history and search.
- v1 is done when all three hold: speced's own spec and tasks live in `spc` and an agent completes a real task without `SPEC.md` or `bd`; every `/ck:*` command has a working `spc` version; `joeff` is in daily use on a spec imported from its `SPEC.md`.
- v1 must also pass four checks: a slice holds a task and what it cites, and nothing unrelated (V1); bad writes are rejected with a fix (V2, V3, V4, V5); two agents never claim the same task (V6); all past bugs are searchable and every item shows its changes (V7).
- The database is the only source of truth. The export is a generated file that git tracks. Nobody edits it by hand, and agents do not read it.
- The current spec matters more than its past. The database keeps every version, but the export holds only the current items, and a database restored from it starts a new history.
- Claims and runner approvals stay in the local database and are never exported. A claimed task is exported as open.
- A task is open, claimed or done. An epic or a bug is open or done. Other kinds have no status. Done is final: when finished work turns out to be wrong, a bug is added.
- The database is local and git ignores it. All worktrees of a clone share one database, so it lives in the `.speced/` folder of the main checkout. In a bare repo, which has no main checkout, it lives in `.speced/` inside the bare repo folder.
- `spc` uses the export and the config of the worktree it runs in, and runs tests there. If that worktree has no config, `spc` uses the one in the main checkout, if there is one.
- The spec belongs to the project, not to a branch. A task finished on one branch is done on all of them.
- Item kinds are fixed: goal, constraint, interface, research, invariant, epic, task, bug. Kinds and links may change in later versions, so schema migrations exist from the first release.
- Link types are fixed: epic contains task or bug; epic cites invariant, research or interface; task cites invariant, interface or research; task blocks task; task is parent of task; bug is caught by invariant; bug is found in task; invariant is proven by test; item replaces item.
- Spec text is plain English in short, full sentences. Cavekit's symbols and clipped grammar are not used.
- The CLI holds data and rules. Skills hold judgment and call the CLI. `spc` never calls an AI model.
- Out of scope for v1: remote sync, servers, team accounts, an MCP server, custom item kinds, search across projects, an export that holds history, and merging an export into a database that already has items.
- Agents may freely add epics, tasks, bugs, research and new invariants. A change to or removal of the goal, a constraint, an interface, an existing invariant or its test link, or the removal of a link from a task or an epic to an invariant, is put in front of the user through `spc skim`.
- `spc skim` is not a hard gate by default, and agents may run it. The words "approve" and "review" are not used for it.
- Until `spc` hosts itself, Beads is the only task list for this repo. §T stays empty, and each Beads issue names the § items it cites.
- By default, a change to an agreed item takes effect at once and is marked as not skimmed. With `gate = "hard"` in the config, the old version stays in force until the change is skimmed.
- A task gets a summary of its epic, not the full text of what the epic cites. Closing a task proves only what the task cites. Closing an epic proves everything the epic cites.
- The config names one runner per test tool, so a project can use several. `spc` has no built-in knowledge of how any test tool reports results.
- `rusqlite` with the `bundled` feature opens SQLite. Full-text search uses FTS5.

## §I INTERFACES
- cmd: `spc init` creates `.speced/` in the repo, makes git ignore the database through `.git/info/exclude`, and sets `text eol=lf` for the export in `.speced/.gitattributes`. Running it again creates only what is missing.
- cmd: `spc import <file>` loads a cavekit `SPEC.md` or an `spc` export. An export loads only into an empty database.
- cmd: `spc export` writes the export file. `--force` overwrites an export that holds changes the database does not have.
- cmd: `spc prime` prints a short session summary: the goal, work in progress, ready tasks and the main commands. A session-start hook runs it.
- cmd: `spc add <kind> "<text>"` adds an item. `--name <name>` sets its short name. Without it, `spc` makes the name from the first five words of the text, and refuses if that name is taken or the text has no usable words.
- cmd: `spc add`, `spc edit` and `spc note` read the text from stdin when it is given as `-`. Blank space around a text is dropped, line endings become LF, and an empty text is refused.
- cmd: `spc edit <item> "<text>"` changes an item and keeps the old version.
- cmd: `spc note <item> "<text>"` adds a dated note to the end of a task, an epic or a bug, even after it is done. Other kinds have no notes.
- cmd: `spc rename <item> <name>` changes an item's short name.
- cmd: `spc remove <item>` removes an item and its links, and keeps both in history. A removed item can still be found, but it can no longer be changed and takes no notes.
- cmd: `spc link <item> <link type> <item>` adds a checked link. `spc unlink <item> <link type> <item>` removes one.
- cmd: `spc prove <invariant> <runner>:<test>` names a test that proves an invariant. `--remove` takes the test off again.
- cmd: `spc ready` lists unblocked tasks that nobody has claimed.
- cmd: `spc claim <task>` takes a task. `spc release <task>` makes a claimed task open again, whoever claimed it.
- cmd: `spc slice <task>` prints the task with its notes, everything it cites, the goal and a summary of its epic.
- cmd: `spc done <task>` runs the tests for the cited invariants, then closes the task. `--unverified "<reason>"` closes it without proof.
- cmd: `spc done <epic>` runs the tests for every invariant the epic cites, then closes the epic.
- cmd: `spc done <bug>` runs the tests for every invariant that catches the bug, then closes the bug. A bug that no invariant catches closes only with `--unverified "<reason>"`.
- cmd: `spc verify --all` runs the full test suite. The build skill calls it at the end of each session.
- cmd: `spc skim short` lists changes that are not skimmed, one per line, and leaves them unmarked.
- cmd: `spc skim full` shows each change before and after, then marks it as skimmed. With the hard gate on, it asks for a typed confirmation first.
- cmd: `spc search "<text>"` searches all items and their notes, including replaced items.
- cmd: `spc history <item>` shows how an item changed.
- cmd: `spc check` reports structural problems, invariants with no test, and tasks closed with `--unverified`.
- cmd: `spc sql "<query>"` runs a read-only query.
- output: compact text by default. Every command accepts `--json`.
- output: results go to stdout and errors go to stderr, also with `--json`. The exit code is 0 for success, 1 when `spc` refuses or fails, and 2 when the command is typed wrong.
- output: a JSON error is `{"error": {"code": "unknown_item", "message": "No item is called T99.", "fix": "Run spc search to find the item."}}`. A `code` keeps its meaning between versions.
- id: each item has a permanent random ID of 8 characters, such as `k7f2m9xq`, shown as the shortest unique prefix, and a label such as `T12-token-expiry` made of kind, number and name.
- id: a label starts with the capital letter of its kind: G for goal, C for constraint, I for interface, R for research, V for invariant, E for epic, T for task and B for bug. A name uses lowercase letters, digits and single hyphens between them.
- id: commands accept the random ID or the start of it, `T12`, `token-expiry` or `T12-token-expiry`. Commit messages carry the label and the full random ID: `T12-token-expiry (k7f2m9xq)`.
- file: `.speced/` holds the database `spec.db`, the export `export.jsonl` and the config `config.toml`. Git tracks the export and the config.
- file: the first line of the export names its format and gives the next free number of each kind. Every other line is one item with its ID, label, text, notes, status, links and proof.
- config: each `[runner.<name>]` table has `test`, `passed` and `all`. For cargo: `test = ["cargo", "test", "{test}", "--", "--exact"]`, `passed = '^test {test}( - should panic)? \.\.\. ok$'` and `all = ["cargo", "test"]`.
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
V1: A slice contains the task with its notes, every item it cites and the goal in full. It never contains a constraint. If the task is in an epic, the slice adds the epic's title and one line, with its ID, for each other item the epic cites. It contains nothing else.
V2: A link to an item that does not exist, or between kinds the link type does not allow, is rejected.
V3: Random IDs never change. New items never reuse a number within a kind, even after removal. Names are unique within a kind, and a name that an item has had is never given to another item of that kind.
V4: A task goes only from open to claimed, from claimed to open, or from claimed to done. An epic or a bug goes only from open to done. Any other status change is rejected, and so is a cycle of blocking tasks.
V5: Every rejected write leaves the database unchanged and prints an error that says how to fix the call.
V6: When several processes claim the same task at the same time, exactly one succeeds. This holds across worktrees.
V7: Edits, removals and replacements keep every earlier version, and search and history can find them.
V8: Links and the export refer to items by random ID, so renaming an item never breaks a link.
V9: When a label's number and name point to different items, `spc` reports the mismatch and suggests the right item. It never silently opens the wrong one.
V10: A renamed item can still be found by its old name.
V11: Exporting the same data always gives the same bytes, with one item per line in a fixed order. Importing an export into an empty database and exporting again gives the same file.
V12: Importing an export into a database that already has items is refused, and nothing changes.
V15: Writes to an empty database are refused while an export with items exists. `spc export` refuses to overwrite an item or text that the database has never held, unless `--force` is given. An export that is only behind blocks nothing.
V16: Without `--unverified`, `spc done` closes a task, an epic or a bug only if every invariant that it cites or that catches it names at least one test, and each of those tests is seen to run and pass. A test passes only if its command exits 0 and an output line matches the `passed` pattern.
V17: `spc done` records the test result and the commit. `--unverified` requires a reason, which is recorded.
V18: `spc` runs a runner command from the config only after the user has approved it once in that clone, and asks again when the command changes.
V19: `spc sql` cannot change the database.
V20: Every change to or removal of an agreed item is listed by `spc skim` until `spc skim full` marks it.
V21: With the hard gate on, slices and proofs use the old version of an item until its change is skimmed.
V22: An epic closes only when every task and bug it contains is closed.
V23: A test that is ignored or skipped never counts as passed.
V24: A test name that starts with `-` is rejected when it is recorded, imported or run.
V25: A change to any field of a runner, including `passed`, needs the user's approval again before `spc` uses that runner.
V26: A task that cites no invariant closes only with `--unverified` and a reason.
V27: Removing a link from a task or an epic to an invariant is listed by `spc skim` until `spc skim full` marks it.
V28: A recorded test result says whether the worktree had uncommitted changes.
V29: A name or ID that matches more than one item is rejected, and the error lists the matches.
V30: A cycle of parent tasks or of replacements is rejected.
V31: Adding a note never changes the item's text or its earlier notes. When several processes add notes to the same item at the same time, every note is kept.

## §T TASKS
id|status|task|cites

## §B BUGS
id|date|cause|fix
