# Set up speced in a project

`speced-install` adds speced to a project, and updates it later. It needs `bd`, `git` and Nushell
(`nu`). These steps were tried in scratch repos with bd 1.3.4 on Windows on 2026-12-09. `<p>` is the
prefix of the project, which starts every item ID.

## Install

Run these lines in Nushell, in the folder of the project. They get the script from GitHub, run it,
and remove the download. The script leaves its own copy in `.beads/scripts/`:

```
let url = "https://raw.githubusercontent.com/arijit-gogoi/speced/main/.beads/scripts/speced-install.nu"
http get --raw $url | save speced-install.nu
nu speced-install.nu
rm speced-install.nu
```

If the machine has a clone of speced, run its script instead, and name the project:

```
nu <speced>/.beads/scripts/speced-install.nu <project>
```

The script does these things, and prints each file and setting that it changed:

1. If the project has no Beads database, it runs `bd init --skip-agents --non-interactive`. The
   prefix is then the name of the folder. To choose it, create the database before the script runs:
   `bd init --prefix <p> --skip-agents --non-interactive`. `--skip-agents` keeps `bd init` from
   adding its Beads blocks to `AGENTS.md` and `CLAUDE.md`, and its files for Codex and Cursor.
   PRIME replaces them.
2. It copies `PRIME.md`, the four formulas and the three scripts into `.beads/`, from `main` of
   `https://github.com/arijit-gogoi/speced`. `--from <folder>` takes them from a clone of speced
   instead. The script refuses a clone in which these files have changes that are not committed.
3. It adds the six spec kinds to `types.custom`, and keeps the kinds that the project has.
4. It adds lines that run `speced-lint --tests` to the `pre-push` hook of git, after what is there.
   It adds two hooks to `.claude/settings.json`: `bd prime --hook-json` at the start of each Claude
   Code session, and `speced-lint --hook` after each shell command, so that Claude sees the errors
   after a change to the spec. It keeps the hooks that the project has. `--no-hooks` leaves both
   files alone.
5. It writes the commit of the source into `.beads/speced-version`.

It never changes an item, `CLAUDE.md`, `AGENTS.md` or a `custom.speced` setting.

Then finish by hand:

1. In `CLAUDE.md`, one line is enough: "The spec and the tasks live in Beads. `bd prime` prints how
   to work with them."

2. If the invariants name tests, set the command that runs one of them. `{test}` stands for its name
   and `{file}` for its file: `bd config set custom.speced.test "cargo test {test}"`. The name goes
   into the command as it is. If the test runner takes a pattern, escape it in Nushell. For Bun:

   ```
   bun test {file} -t (r#'{test}'# | str replace -ar '[\\^$.|?*+()\[\]{}]' '\$0')
   ```

   `speced-lint --tests` runs the tests one after the other. If no two tests share a file or a
   folder, run them in parallel: `bd config set custom.speced.parallel true`. The tests of joeff
   share folders and fail in parallel, so joeff leaves it unset.

3. Commit `.beads/` and `.claude/`, and push the code:

   ```
   git add .beads .claude
   git commit -m "chore: add speced"
   git push
   ```

4. Push the data. The Beads data is backed up to the git remote of the project, in
   `refs/dolt/data`. The plain `bd dolt push` refuses to adopt the git origin on its own, and
   `bd dolt remote add` refuses a URL that matches the git origin. So give consent on the first push:

   ```
   bd dolt push --yes
   ```

   It adds the Dolt remote `origin`, sets `sync.remote`, and commits `.beads/config.yaml`. Run
   `git push` again for that commit. Later pushes need only `bd dolt push`.

5. Check the backup. In a new clone, `bd bootstrap` restores the items and the kinds:

   ```
   git clone <url> check
   cd check
   bd bootstrap
   bd list --type goal --status pinned
   ```

On Windows with git from scoop, put the real git first on PATH before `bd dolt push` or `bd bootstrap`.
Dolt starts git detached, and the scoop shim then opens a console window for each git call:

```
$env:PATH = "C:\Users\hp\scoop\apps\git\current\ucrt64\bin;$env:PATH"
```

## Update

A project does not edit `PRIME.md`, the formulas or the scripts, because an update overwrites them.
Change them in speced.

```
nu .beads/scripts/speced-install.nu --check   # exits with 1 if this copy is not the newest
nu .beads/scripts/speced-install.nu           # get the newest files
```

`--check` changes nothing. It compares `.beads/speced-version` with the newest commit on `main` of
speced, so it exits with 1 after every commit there, also one that changed no file of the project.
After an update, read `git diff`, run the tests of the project, and commit.

## Where the hooks are

`bd init` sets `core.hooksPath` to `.beads/hooks`, and the `pre-push` lines go into that folder.
`bd hooks install` replaces the Beads section of the hook and keeps the lines of speced after it.
If `git config core.hooksPath` prints nothing, the lines are in `.git/hooks/pre-push`. Git does not
track that file, so run `speced-install` in each clone.

The hook of `speced-lint` for Claude Code was tried in a live session on 2026-12-09: after
`bd update` unpinned an invariant, Claude saw the error.

## Keep the spec out of git

`bd dolt push` publishes the spec to everyone who can read the remote. To keep the data on this
machine instead, do the following. Back it up some other way before you remove a `SPEC.md`.

1. Create the database without the agent files and hooks, and keep `.beads/` out of git:

   ```
   bd init --prefix <p> --skip-agents --skip-hooks --setup-exclude --non-interactive
   ```

2. Turn off sync:

   ```
   bd config set dolt.local-only true
   bd dolt remote remove origin
   bd config unset sync.remote
   ```

   The second command fails with `unknown remote: 'origin'` if `bd init` added no remote. That is fine.

3. `bd init` creates or edits `.gitignore`, and leaves `.beads.gate.lock` in the root. Undo the first and
   exclude the second:

   ```
   git checkout -- .gitignore              # or delete it, if bd init created it
   Add-Content .git\info\exclude ".beads.gate.lock"
   ```

4. Run `speced-install` with `--no-hooks`, because the hooks would be committed. Run
   `nu .beads/scripts/speced-lint.nu` by hand instead.

5. Check that git sees nothing of Beads: `git status --short` lists no `.beads` path.
