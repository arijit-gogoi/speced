# Install speced into a project, or update it.
#
#   nu speced-install.nu [<project>]            install or update
#   nu speced-install.nu [<project>] --check    compare the versions only
#
# It copies PRIME.md, the formulas and the scripts into `.beads/` of the
# project, sets the kinds, adds the hooks, and writes the commit of the
# source into `.beads/speced-version`. It never changes an item, CLAUDE.md,
# AGENTS.md or a `custom.speced` setting.
#
# Exit codes: 0 for success, 1 when --check finds another version, 2 for
# an error.

const REPO = "https://github.com/arijit-gogoi/speced"
const BRANCH = "main"
const KINDS = [goal constraint interface finding invariant principle]
const STAMP = ".beads/speced-version"
# This file, to compare it with the copy in the source.
const SELF = path self

const PRE_PUSH = "# speced: check the spec before a push.
if [ -f .beads/scripts/speced-lint.nu ]; then
  nu .beads/scripts/speced-lint.nu --tests || exit 1
fi
"

const PRIME_HOOK = {
    matcher: ""
    hooks: [{type: "command", command: "bd prime --hook-json"}]
}

const LINT_HOOK = {
    matcher: "Bash|PowerShell"
    hooks: [{
        type: "command"
        command: "nu --stdin \"$CLAUDE_PROJECT_DIR/.beads/scripts/speced-lint.nu\" --hook"
    }]
}

# Stop with an error. `main` prints it and exits with 2.
def fail [text: string] {
    error make {msg: $text}
}

# Run git and return its trimmed output, or null when git fails.
def --wrapped git-out [dir: path, ...args: string] {
    let r = (^git -C $dir ...$args | complete)
    if $r.exit_code == 0 { $r.stdout | str trim } else { null }
}

def temp-root [] {
    $env.TEMP? | default ($env.TMPDIR? | default "/tmp")
}

# The commit of the source, without a copy of its files.
def source-commit [from?: path] {
    if $from != null {
        let c = (git-out $from rev-parse HEAD)
        if $c == null { fail $"($from) is not a git repo with a commit" }
        $c
    } else {
        let r = (^git ls-remote $REPO $"refs/heads/($BRANCH)" | complete)
        let c = ($r.stdout | str trim | split row "\t" | first)
        if $r.exit_code != 0 or ($c | is-empty) {
            fail $"cannot read ($BRANCH) of ($REPO): ($r.stderr | str trim)"
        }
        $c
    }
}

# The folder that holds the source files, its commit, and whether the
# folder is a temporary clone that must be removed.
def source-open [from?: path] {
    if $from != null {
        let commit = (source-commit $from)
        let dirty = (git-out $from status --porcelain "--" .beads/PRIME.md .beads/formulas .beads/scripts)
        if not ($dirty | is-empty) {
            fail $"($from) has changes that are not committed:\n($dirty)"
        }
        {dir: $from, commit: $commit, temp: false}
    } else {
        let dir = (temp-root | path join $"speced-install-(random chars --length 8)")
        let r = (^git clone --quiet --depth 1 --branch $BRANCH $REPO $dir | complete)
        if $r.exit_code != 0 {
            fail $"cannot clone ($REPO): ($r.stderr | str trim)"
        }
        {dir: $dir, commit: (git-out $dir rev-parse HEAD), temp: true}
    }
}

# The files to copy, as paths below the root of the source.
def source-files [dir: path] {
    let formulas = (ls ($dir | path join .beads formulas)
        | get name | path basename
        | where { $in =~ '^se-.*\.formula\.toml$' }
        | each { $".beads/formulas/($in)" })
    let scripts = (ls ($dir | path join .beads scripts)
        | get name | path basename
        | where { $in =~ '^speced-.*\.nu$' }
        | each { $".beads/scripts/($in)" })
    [".beads/PRIME.md"] ++ ($formulas | sort) ++ ($scripts | sort)
}

def bytes [file: path] {
    open --raw $file | into binary
}

# Write a file only if its content differs. Return its name if it changed.
def write-if-new [project: path, rel: string, content: binary] {
    let target = ($project | path join $rel)
    if ($target | path exists) and ((bytes $target) == $content) {
        return []
    }
    mkdir ($target | path dirname)
    $content | save --force --raw $target
    [$rel]
}

def stamp-of [project: path] {
    let file = ($project | path join $STAMP)
    if ($file | path exists) { open --raw $file | str trim } else { "none" }
}

# Add the kinds that are missing, and keep the ones the project has.
def set-kinds [] {
    let r = (^bd config get types.custom --json | complete)
    if $r.exit_code != 0 {
        fail $"bd config get types.custom failed: ($r.stdout)($r.stderr)"
    }
    let have = ($r.stdout | from json | get -o value | default ""
        | split row "," | str trim | where { not ($in | is-empty) })
    let missing = ($KINDS | where { $in not-in $have })
    if ($missing | is-empty) { return [] }
    let r = (^bd config set types.custom ($have ++ $missing | str join ",") | complete)
    if $r.exit_code != 0 {
        fail $"bd config set types.custom failed: ($r.stdout)($r.stderr)"
    }
    ["types.custom"]
}

# Add the lines that run speced-lint before a push, after what is there.
def add-pre-push [project: path] {
    let dir = (git-out $project rev-parse --git-path hooks)
    if $dir == null {
        print "skipped the pre-push hook: the project is not a git repo"
        return []
    }
    let file = ($project | path join $dir | path join pre-push)
    let old = if ($file | path exists) { open --raw $file } else { "" }
    if ($old | str contains "speced-lint.nu") { return [] }
    let head = if ($old | is-empty) {
        "#!/bin/sh\n"
    } else if ($old | str ends-with "\n") {
        $old
    } else {
        $old + "\n"
    }
    mkdir ($file | path dirname)
    $head + $PRE_PUSH | save --force --raw $file
    if $nu.os-info.name != "windows" { ^chmod +x $file }
    # The hooks folder may be outside the project. Then print the full path.
    let name = (try { $file | path relative-to $project } catch { $file })
    [($name | str replace --all '\' '/')]
}

# Add the two hooks for Claude Code, and keep the entries that are there.
def add-claude-hooks [project: path] {
    let rel = ".claude/settings.json"
    let file = ($project | path join $rel)
    let old = if ($file | path exists) { open --raw $file } else { "" }
    let cfg = if ($old | str trim | is-empty) { {} } else { $old | from json }
    let add = ([
        (if not ($old | str contains "bd prime") { {event: SessionStart, entry: $PRIME_HOOK} })
        (if not ($old | str contains "speced-lint.nu") { {event: PostToolUse, entry: $LINT_HOOK} })
    ] | compact)
    if ($add | is-empty) { return [] }
    let hooks = ($add | reduce --fold ($cfg | get -o hooks | default {}) {|a, acc|
        $acc | upsert $a.event (($acc | get -o $a.event | default []) | append [$a.entry])
    })
    mkdir ($file | path dirname)
    ($cfg | upsert hooks $hooks | to json --indent 2) + "\n" | save --force --raw $file
    [$rel]
}

def install [project: path, src: record, no_hooks: bool] {
    cd $project
    let created = if ($project | path join .beads metadata.json | path exists) { [] } else {
        let r = (^bd init --skip-agents --non-interactive --quiet | complete)
        if $r.exit_code != 0 { fail $"bd init failed: ($r.stdout)($r.stderr)" }
        ["created the Beads database (bd init --skip-agents)"]
    }
    let copied = (source-files $src.dir | each {|rel|
        write-if-new $project $rel (bytes ($src.dir | path join $rel))
    } | flatten)
    let kinds = (set-kinds)
    let hooks = if $no_hooks { [] } else {
        (add-pre-push $project) ++ (add-claude-hooks $project)
    }
    let stamp = (write-if-new $project $STAMP ($"($src.commit)\n" | into binary))
    $created ++ ($copied ++ $kinds ++ $hooks ++ $stamp | each { $"changed ($in)" })
}

def start [project: path, from: any, no_hooks: bool, check: bool] {
    if $check {
        let have = (stamp-of $project)
        let want = (source-commit $from)
        print $"project: ($have)"
        print $"source:  ($want)"
        if $have != $want { exit 1 }
        return
    }

    let src = (source-open $from)
    # A copy that differs from the one in the source would set the kinds
    # and hooks it knows, not those of the source. Then the copy in the
    # source does the install.
    let newest = ($src.dir | path join .beads scripts speced-install.nu)
    if ($newest | path exists) and ((bytes $newest) != (bytes $SELF)) {
        let flags = if $no_hooks { [--no-hooks] } else { [] }
        let r = (^nu $newest $project --from $src.dir ...$flags | complete)
        if $src.temp { try { rm -rf $src.dir } }
        print --no-newline $r.stdout
        if $r.exit_code != 0 {
            fail ($r.stderr | str trim | str replace --regex '^speced-install: ' '')
        }
        return
    }
    let result = (try { {changed: (install $project $src $no_hooks)} } catch {|e| {error: $e.msg} })
    if $src.temp { try { rm -rf $src.dir } }
    if "error" in $result { fail $result.error }
    for c in $result.changed { print $c }
    if ($result.changed | is-empty) {
        print $"up to date with ($src.commit)"
    } else {
        print $"speced is at ($src.commit)"
    }
}

# Install speced into a project, or update it.
def main [
    project?: path    # The folder of the project. Without it, the current folder
    --from: path      # Take the files from this clone of speced, not from GitHub
    --no-hooks        # Add no pre-push hook and no hooks for Claude Code
    --check           # Change nothing. Exit with 1 when the versions differ
] {
    let project = ($project | default $env.PWD | path expand)
    let from = if $from == null { null } else { $from | path expand }
    try {
        if ($project | path type) != "dir" { fail $"($project) is not a folder" }
        start $project $from $no_hooks $check
    } catch {|e|
        print -e $"speced-install: ($e.msg)"
        exit 2
    }
}
