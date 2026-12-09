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

1. Create the database. `bd init` commits its files and adds a Beads block to `AGENTS.md` and
   `CLAUDE.md`:

   ```
   bd init --prefix <p> --non-interactive
   ```

2. Copy the speced files, and set the kinds:

   ```
   New-Item -ItemType Directory -Force .beads\formulas
   Copy-Item <speced>\.beads\PRIME.md .beads\
   Copy-Item <speced>\.beads\formulas\*.toml .beads\formulas\
   bd config set types.custom goal,constraint,interface,finding,invariant
   ```

   `bd prime` now prints PRIME.md, and `bd formula list` shows 8 formulas. To use the formulas in every
   project instead, copy them to `~/.beads/formulas/`.

3. Commit `.beads/` and push the code:

   ```
   git add .beads
   git commit -m "chore: add speced"
   git push
   ```

4. Push the data. The plain `bd dolt push` refuses to adopt the git origin on its own, and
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

4. Copy the speced files and set the kinds, as in step 2 of the private repo.

5. Check that git sees nothing of Beads: `git status --short` lists no `.beads` path.
