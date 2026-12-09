# Set up speced in a project

These steps were tried in scratch repos with bd 1.3.4 on Windows on 2026-12-09. `<p>` is the prefix of
the project, which starts every item ID. `<speced>` is the folder of this repo.

On Windows with git from scoop, put the real git first on PATH before `bd dolt push` or `bd bootstrap`.
Dolt starts git detached, and the scoop shim then opens a console window for each git call:

```
$env:PATH = "C:\Users\hp\scoop\apps\git\current\ucrt64\bin;$env:PATH"
```

## Private repo

The Beads data is backed up to the git remote of the project, in `refs/dolt/data`.

1. Create the database. `bd init` commits its files. `--skip-agents` keeps it from adding its Beads
   blocks to `AGENTS.md` and `CLAUDE.md` and its files for Codex and Cursor. PRIME replaces them:

   ```
   bd init --prefix <p> --skip-agents --non-interactive
   ```

   In `CLAUDE.md`, one line is enough: "The spec and the tasks live in Beads. `bd prime` prints how
   to work with them."

2. Copy the speced files, and set the kinds:

   ```
   New-Item -ItemType Directory -Force .beads\formulas, .beads\scripts
   Copy-Item <speced>\.beads\PRIME.md .beads\
   Copy-Item <speced>\.beads\formulas\*.toml .beads\formulas\
   Copy-Item <speced>\.beads\scripts\*.nu .beads\scripts\
   bd config set types.custom goal,constraint,interface,finding,invariant
   ```

   `bd prime` now prints PRIME.md, and `bd formula list` shows 4 formulas. To use the formulas in every
   project instead, copy them to `~/.beads/formulas/`. The scripts need Nushell (`nu`).

3. Add the hooks that run `speced-lint`. `bd init` sets `core.hooksPath` to `.beads/hooks`. Add these
   lines at the end of `.beads/hooks/pre-push`, after the Beads section, which `bd hooks install`
   replaces without touching the rest:

   ```
   # speced: check the spec before a push.
   if [ -f .beads/scripts/speced-lint.nu ]; then
     nu .beads/scripts/speced-lint.nu --tests || exit 1
   fi
   ```

   Then create `.claude/settings.json` with two hooks. The first prints PRIME at the start of each
   session. The second lets Claude see the errors after each change to the spec:

   ```json
   {
     "hooks": {
       "SessionStart": [
         {
           "matcher": "",
           "hooks": [
             { "type": "command", "command": "bd prime --hook-json" }
           ]
         }
       ],
       "PostToolUse": [
         {
           "matcher": "Bash|PowerShell",
           "hooks": [
             {
               "type": "command",
               "command": "nu --stdin \"$CLAUDE_PROJECT_DIR/.beads/scripts/speced-lint.nu\" --hook"
             }
           ]
         }
       ]
     }
   }
   ```

   If `git config core.hooksPath` prints nothing, `bd init` added no hooks. Then put the lines in
   `.git/hooks/pre-push` instead, after a first line `#!/bin/sh`. Git does not track that file.

   The PostToolUse hook was tried in a live Claude Code session on 2026-12-09: after `bd update`
   unpinned an invariant, Claude saw the error.

   If the invariants name tests, set the command that runs one of them. `{test}` stands for its name
   and `{file}` for its file: `bd config set custom.speced.test "cargo test {test}"`. The name goes
   into the command as it is. If the test runner takes a pattern, escape it in Nushell. For Bun:

   ```
   bun test {file} -t (r#'{test}'# | str replace -ar '[\\^$.|?*+()\[\]{}]' '\$0')
   ```

   `speced-lint --tests` runs the tests one after the other. If no two tests share a file or a
   folder, run them in parallel: `bd config set custom.speced.parallel true`. The tests of joeff
   share folders and fail in parallel, so joeff leaves it unset.

4. Commit `.beads/` and `.claude/`, and push the code:

   ```
   git add .beads .claude
   git commit -m "chore: add speced"
   git push
   ```

5. Push the data. The plain `bd dolt push` refuses to adopt the git origin on its own, and
   `bd dolt remote add` refuses a URL that matches the git origin. So give consent on the first push:

   ```
   bd dolt push --yes
   ```

   It adds the Dolt remote `origin`, sets `sync.remote`, and commits `.beads/config.yaml`. Run
   `git push` again for that commit. Later pushes need only `bd dolt push`.

6. Check the backup. In a new clone, `bd bootstrap` restores the items and the kinds:

   ```
   git clone <url> check
   cd check
   bd bootstrap
   bd list --type goal --status pinned
   ```

## Public repo

A push would publish the spec, so the data stays on this machine. Back it up some other way before you
remove a `SPEC.md`.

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

4. Copy the speced files and set the kinds, as in step 2 of the private repo. Add no hooks, because
   they would be committed. Run `nu .beads/scripts/speced-lint.nu` by hand instead.

5. Check that git sees nothing of Beads: `git status --short` lists no `.beads` path.
