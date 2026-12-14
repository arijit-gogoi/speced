# Spec and tasks in Beads

This project keeps its whole spec and all its tasks in Beads (`bd`). Run `bd prime` to see this text
again. In the commands below, `<p>` is the prefix of the project, which starts every item ID.

## Start here

```
bd list --type goal --status pinned    # find the goal, then read it with bd show
bd list --type principle --status pinned  # the rules of design for all work
bd ready --exclude-type epic           # work that nothing blocks
bd show <id> --json                    # a task with the full text of all it cites
```

Read the goal, the principles and the task you work on. Do not load the whole spec. The plain
`bd show` prints only the titles of linked items, so use `--json` for a task. What its epic cites
counts for the task too, and `bd show <epic> --json` prints it.

## Kinds

| Kind | Letter | What it holds | Status |
|---|---|---|---|
| `goal` | g | What the project must do, in one sentence | pinned |
| `constraint` | c | A limit that is not up for debate | pinned |
| `interface` | i | Something the outside world uses: a command, API, file or setting | pinned |
| `finding` | f | A fact from outside the project, with its source | pinned |
| `invariant` | v | A rule that a test can check and that always holds | pinned |
| `principle` | p | A rule of design that guides all work, such as "parse, don't validate" | pinned |
| `epic` | e | A group of work, described in one or two sentences | open, closed |
| `task` | t | One piece of work | open, closed |
| `bug` | b | What went wrong and its cause | open, closed |
| `spike` | s | A question to answer within a time limit | open, closed |
| `decision` | d | A question that the user answers | open, closed |

- An invariant names its tests in `--acceptance`, so that `speced-lint` can find them: test names split
  by commas, such as `expired_token_is_refused`, or `<file>: <test name>` parts split by "; ".
  If no test can check it, because it depends on judgment, write `manual: <who checks it and why>`
  instead. Use this only when a test is not possible.
- A finding gives its source in the description. Mark a claim without one as "not verified".
- A principle applies to all work without a link. Unlike a constraint, code may break it, but only
  when the user accepts the break. Record the break as a decision that tracks the principle and
  blocks the task. When the user accepts it, close it with
  `bd close <d> --reason "accepted: <their words>"`. `bd dep list <principle> --direction up` lists
  the breaks.
- An unanswered question that blocks work is a spike, never a guess.
- A risk is a decision with the label `risk`, which blocks the tasks it affects. When the user
  accepts it, close it with `bd close <d> --reason "accepted: <their words>"`, and it is not raised
  again unless its evidence changes. When they reject it, it stays open until `se-spec` has made the
  change. `bd list --all --type decision --label risk` lists them.

## Small projects

A small project may use only goals, invariants, tasks and bugs, with `se-build` for tasks and
`se-review` with `subject=bug` for bugs. Add the other kinds when they are needed: a constraint for a
limit, an interface when others use the project, a finding for a fact from outside, a spike or a
decision for an open question.

## Links

| Link | Command |
|---|---|
| A task or epic must keep an invariant | `bd dep add <task> <invariant> -t validates` |
| A task or epic uses an interface or finding | `bd dep add <task> <interface> -t tracks` |
| An invariant catches a bug | `bd dep add <bug> <invariant> -t validates` |
| A finding answers a spike | `bd dep add <finding> <spike> -t discovered-from` |
| A decision accepts the break of a principle | `bd dep add <decision> <principle> -t tracks` |
| Work was found during other work | `bd dep add <new> <work> -t discovered-from` |
| A task waits for a task, spike or decision | `bd dep add <task> <blocker>` |
| A task, bug, spike or decision belongs to an epic | `bd dep add <task> <epic> -t parent-child` |

Beads does not check which kinds a link joins, so use only these. `--spec-id docs/auth.md#expiry`
points to background reading. It never replaces a link: what a task must obey is an item.

## Add and change items

```
bd list --all --type invariant --limit 0      # the highest number so far, closed items included
bd create "<title>" --id <p>-v12 -t invariant --status pinned -d "<text>" --acceptance "<tests>"
bd create "<title>" --id <p>-t7 -d "<text>" --deps "parent-child:<p>-e1,validates:<p>-v12"
bd update <id> -d "<text>"                    # bd history <id> --events shows the old text
bd supersede <old> --with <new>               # then move the links, see below
```

- A new item takes the number after the highest one of its kind. Numbers are never used again, so
  never run `bd delete` on an item of the spec.
- For text with quotes or backticks, use `--body-file <file>`, or `--body-file -` for stdin.
- After `bd supersede`, open work still cites the old item. Find it with
  `bd dep list <old> --direction up`, then use `bd dep remove` and `bd dep add`.
- To drop a pinned item, use `bd close <id> --force --reason "<why>"`. Use `--force` for nothing else.
- Never run `bd edit`. It opens an editor and hangs.
- `bd search` looks only at titles and IDs. `bd query "description=<word>"` looks at the text.

## Which formula to run

| The user wants to | Formula | It may change |
|---|---|---|
| write or change the spec, or sharpen a vague idea | `se-spec` | every kind |
| answer a question with facts | `se-spike` | its spike, `<idea>-spike` files, new findings, and links to them |
| test a plan before risky work | `se-review`, `subject=plan` | gates, risks, new invariants, tests in acceptance criteria, tasks, bugs, links |
| record a bug or a failed test, and fix it | `se-review`, `subject=bug` | the same, and the test and the fix |
| compare the spec with the code | `se-review`, `subject=code` | the same as for a plan |
| improve the design of a module | `se-review`, `subject=module` | the same as for a plan; `se-build` changes the code |
| build a task | `se-build` | the status of tasks, gates, code |

```
bd formula show <formula>                      # its variables
bd mol wisp <formula> --var <name>=<value>     # start it; this prints the ID of the run
bd mol current <run>                           # the next step; bd show <step> has its instructions
bd close <step>                                # finish a step
bd mol burn <run> --force                      # remove the run when it is finished
```

- Fit the process to the change. A small fix needs only `se-build`. Use the others when the idea is
  vague or a mistake would cost a lot.
- Only three changes wait for the user: a change to a goal, a constraint or a principle, a change to
  the text of an existing invariant, and the removal of an interface. Show each one before you write
  it, and wait. Everything else is written without asking: new invariants, tests added to existing ones,
  tasks, bugs, and new, changed, merged or deepened interfaces. An interface is removed when it is
  closed and nothing replaces it. Before you ask, open the graph of what links to it, see Scripts.
- Do the steps in order, and follow the text of each step. To skip one, close it with a reason.
  When a step tells you to stop, burn the run.
- `bd mol wisp list` shows runs that an earlier session left open.
- An approval step belongs to the user. Close it only after they said yes to what it asks. Use
  `bd close` and never `bd gate resolve`, which ignores the order of the steps.
- A proof gate belongs to `se-build`. Resolve it only after you saw every named test run and pass, and
  name the tests and the commit in `--reason`. When you give a task back, the reason says "not proven".

## Scripts

```
nu .beads/scripts/speced-lint.nu           # check the rules of the spec
nu .beads/scripts/speced-lint.nu --tests   # also check that the named tests exist and pass
nu .beads/scripts/speced-view.nu           # print the whole spec as one Markdown document
nu .beads/scripts/speced-view.nu --open    # the same as an HTML page, opened in the browser
nu .beads/scripts/speced-view.nu --graph <id> --open   # draw what links to an item as SVG
nu .beads/scripts/speced-install.nu           # update speced in this project from GitHub
nu .beads/scripts/speced-install.nu --check   # only say whether this copy is the newest
```

- `speced-lint` reports links between the wrong kinds, spec items that are not pinned, IDs whose
  letter does not match the kind, open work that cites a closed item, missing `--spec-id` files and
  formula conditions with an unknown value. These are errors, and it exits with 1. Invariants without
  tests or `manual:`, and findings without a source, are warnings.
- `--tests` looks for each test name in its file, or in the files that git tracks, and runs it with the
  command in `custom.speced.test`. In it, `{test}` stands for the name and `{file}` for the file.
  Nushell runs the command. Set it once:
  `bd config set custom.speced.test "cargo test {test}"`. The tests run one after the other, or in
  parallel after `bd config set custom.speced.parallel true`. Set it only if no two tests share a
  file or a folder.
- `speced-install` adds hooks that run `speced-lint` after `bd` changes the spec, and `--tests`
  before `git push`. If the project has no such hooks, run it yourself after you change the spec
  and before you push.
- `speced-install` overwrites `PRIME.md`, the formulas and the scripts with those on `main` of
  speced, and writes the commit it took into `.beads/speced-version`. So never edit these files
  in a project: change them in speced. It changes no item.
- `--graph <id>` draws the item with its full title and description, the items that link to it
  with the type of each link, and what else those items link to. Those show their full titles. Closed items are dashed. `--open` saves it in the temp folder and opens
  it. Without `--open`, it prints the SVG. It needs no other program.
- Read the output of `speced-view`, but never commit it. Beads stays the only source.

## Writing

Write plain English in short, full sentences. State one idea per item. Keep code, paths, numbers and
error messages exact. A good invariant describes behavior that a test can check: "A token whose
expiry is now or earlier is refused", not "Auth is correct".

## Work rules

- Use Beads for every task and note. Do not use TodoWrite, TaskCreate or Markdown task lists.
- Claim a task before you change code: `bd update <id> --claim`. Give it back with `bd unclaim <id>`.
- Add what you learn about a task with `bd note <id> "<text>"`. Keep facts that concern no item with
  `bd remember "<text>"`.
- Before you say the work is done, close what is finished and create items for what is left.
- Follow the project's own instructions about git. Without any, ask before you commit or push.
