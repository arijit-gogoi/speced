# speced-lint: check the rules of a speced spec in Beads.
#
#   nu .beads/scripts/speced-lint.nu           check the structure
#   nu .beads/scripts/speced-lint.nu --tests   also run the named tests
#   nu --stdin .beads/scripts/speced-lint.nu --hook
#                                              for a Claude Code hook
#
# Errors break a rule of PRIME.md. Warnings need a look. The exit code is
# 1 when there is an error, and 2 in hook mode, so that Claude sees it.

const SPEC_KINDS = {
    goal: g, constraint: c, interface: i, finding: f, invariant: v,
    principle: p
}
const WORK_KINDS = {
    epic: e, task: t, bug: b, spike: s, decision: d
}
# Kinds that Beads makes for its own use. They are left out.
const SKIP_KINDS = [gate, molecule, message, event]

# Each allowed link: the kinds it starts from, its type, the kinds it ends at.
const LINKS = [
    [from, type, to];
    [[task, epic, bug], validates, [invariant]]
    [[task, epic], tracks, [interface, finding]]
    [[decision], tracks, [principle]]
    [[finding], discovered-from, [spike]]
    [[task, bug, spike, decision], discovered-from,
        [task, bug, spike, decision, epic]]
    [[task, bug, spike, decision, epic], blocks,
        [task, bug, spike, decision, epic]]
    [[task, bug, spike, decision, epic], parent-child, [epic]]
]

def problem [level: string, id: string, text: string] {
    {level: $level, id: $id, text: $text}
}

# Read every item of the spec from bd.
def load-items [] {
    ^bd --readonly export
    | lines
    | where ($it | str trim) != ""
    | each { from json }
    | where { ($in | get -o _type | default issue) == issue }
    | where { not ($in.id | str contains "-wisp-") }
    | where { ($in | get -o issue_type) not-in $SKIP_KINDS }
}

def check-kinds [items] {
    let known = ($SPEC_KINDS | columns) ++ ($WORK_KINDS | columns)
    $items | where { $in.issue_type not-in $known } | each {|it|
        problem warning $it.id $"kind ($it.issue_type) is not a kind of speced"
    }
}

def check-pinned [items] {
    $items
    | where { $in.issue_type in ($SPEC_KINDS | columns) }
    | where { $in.status not-in [pinned, closed] }
    | each {|it|
        problem error $it.id $"($it.issue_type) has status ($it.status), not pinned"
    }
}

def check-ids [items] {
    $items
    | where { $in.issue_type in ($SPEC_KINDS | columns) }
    | each {|it|
        let letter = ($SPEC_KINDS | get $it.issue_type)
        if ($it.id =~ $"-($letter)\\d+$") {
            null
        } else {
            problem error $it.id $"($it.issue_type) needs an ID that ends in -($letter)<number>"
        }
    }
    | compact
}

def check-links [items] {
    let kinds = ($items | reduce -f {} {|it, acc| $acc | insert $it.id $it.issue_type })
    let known = ($SPEC_KINDS | columns) ++ ($WORK_KINDS | columns)
    $items | each {|it|
        $it | get -o dependencies | default [] | each {|dep|
            let to_kind = ($kinds | get -o $dep.depends_on_id)
            if $to_kind == null or $it.issue_type not-in $known or $to_kind not-in $known {
                # A gate, a run or an item of another kind: not checked here.
                null
            } else if $dep.type == supersedes {
                if $it.issue_type == $to_kind { null } else {
                    problem error $it.id $"a ($it.issue_type) supersedes a ($to_kind) ($dep.depends_on_id)"
                }
            } else {
                let ok = ($LINKS | any {|l|
                    $l.type == $dep.type and $it.issue_type in $l.from and $to_kind in $l.to
                })
                if $ok { null } else {
                    problem error $it.id $"link not allowed: ($it.issue_type) ($dep.type) ($to_kind) ($dep.depends_on_id)"
                }
            }
        } | compact
    } | flatten
}

def check-closed-cites [items] {
    let closed = ($items
        | where { $in.issue_type in [invariant, interface, finding, principle] }
        | where status == closed
        | get id)
    $items | where status != closed | each {|it|
        $it | get -o dependencies | default []
        | where { $in.type in [validates, tracks] }
        | where { $in.depends_on_id in $closed }
        | each {|dep|
            problem error $it.id $"cites the closed item ($dep.depends_on_id)"
        }
    } | flatten
}

# Acceptance criteria that start with "manual:" say how a person or a
# review checks the invariant, because no test can. They name no tests.
def is-manual [text: string] {
    ($text | str trim | str lowercase) starts-with "manual:"
}

# The tests that an invariant names in its acceptance criteria. A line
# holds test names in backticks, or `path: test name` parts split by "; ",
# or plain test names split by commas.
def test-names [text: string] {
    if (is-manual $text) { return [] }
    $text | lines | each {|line|
        let l = ($line | str trim | str replace --regex '^[-*]\s*' '')
        let ticks = ($l | parse --regex '`([A-Za-z0-9_:./\-]+)`' | get capture0)
        if not ($ticks | is-empty) {
            $ticks | each {|t| {file: "", name: $t} }
        } else if ($l =~ '^[^\s:`]+\.[A-Za-z0-9]+:\s*\S') {
            $l | split row --regex ';\s+(?=[^\s:;]+\.[A-Za-z0-9]+:)' | each {|part|
                let p = ($part | parse --regex '^(?<file>[^\s:]+):\s*(?<name>.+)$')
                if ($p | is-empty) { null } else {
                    {file: $p.0.file, name: ($p.0.name | str trim)}
                }
            } | compact
        } else {
            $l | split row --regex '[,;]\s*'
            | each { str replace --regex '\s*\(.*\)$' '' | str trim }
            | where { $in =~ '^[A-Za-z_][A-Za-z0-9_:.]*$' }
            | where { ($in | str lowercase) not-in [none, todo, tbd] }
            | each {|n| {file: "", name: $n} }
        }
    } | flatten | uniq
}

def check-invariants [items] {
    $items
    | where issue_type == invariant
    | where status == pinned
    | each {|it|
        let acc = ($it | get -o acceptance_criteria | default "")
        if ($acc | str trim) == "" {
            problem warning $it.id "invariant names no test in --acceptance"
        } else if (is-manual $acc) {
            null
        } else if (test-names $acc | is-empty) {
            problem warning $it.id "cannot read a test name in --acceptance"
        } else { null }
    }
    | compact
}

def check-findings [items] {
    $items
    | where issue_type == finding
    | where status == pinned
    | where { ($in | get -o description | default "") !~ '(?i)(source|https?://|not verified)' }
    | each {|it| problem warning $it.id "finding gives no source" }
}

def check-spec-ids [items] {
    $items
    | where status != closed
    | where { ($in | get -o spec_id | default "") != "" }
    | each {|it|
        let file = ($it.spec_id | split row "#" | first)
        if ($file =~ '^[a-z]+://') or ($file | path exists) { null } else {
            problem error $it.id $"spec_id names a missing file: ($file)"
        }
    }
    | compact
}

# A step condition such as "{{subject}} == bug" must use a variable of the
# formula and, for a variable with an enum, one of its values.
def check-conditions [] {
    let files = (glob .beads/formulas/*.formula.toml)
    $files | each {|file|
        let f = (open --raw $file | from toml)
        let vars = ($f | get -o vars | default {})
        let name = ($file | path basename)
        $f | get -o steps | default [] | each {|step|
            let cond = ($step | get -o condition)
            if $cond == null { [] } else {
                let parts = ($cond | parse --regex '\{\{(?<var>\w+)\}\}\s*(?<op>==|!=)\s*(?<value>\S+)')
                if ($parts | is-empty) {
                    [(problem error $name $"step ($step.id): cannot read condition ($cond)")]
                } else {
                    let p = ($parts | first)
                    let var = ($vars | get -o $p.var)
                    let value = ($p.value | str trim -c '"' | str trim -c "'")
                    if $var == null {
                        [(problem error $name $"step ($step.id): no variable ($p.var)")]
                    } else if ($var | get -o enum) != null and $value not-in $var.enum {
                        [(problem error $name $"step ($step.id): ($value) is not a value of ($p.var)")]
                    } else { [] }
                }
            }
        } | flatten
    } | flatten
}

def test-exists [t] {
    if $t.file != "" {
        if not ($t.file | path exists) { return false }
        # Source code escapes quotes and backslashes, so compare without them.
        let code = (open --raw $t.file | str replace --all '\' '')
        $code | str contains ($t.name | str replace --all '\' '')
    } else {
        (^git grep -l -w -F -e $t.name | complete).exit_code == 0
    }
}

def check-tests [items] {
    let cmd = (^bd config get custom.speced.test --json | from json
        | get -o value | default "")
    let named = ($items
        | where issue_type == invariant
        | where status == pinned
        | each {|it|
            test-names ($it | get -o acceptance_criteria | default "")
            | each {|t| $t | insert id $it.id }
        }
        | flatten)
    let missing = ($named | where { not (test-exists $in) } | each {|t|
        let where = if $t.file == "" { "" } else { $" in ($t.file)" }
        problem error $t.id $"test is not in the code($where): ($t.name)"
    })
    if $cmd == "" {
        return ($missing | append (problem warning "-" "no test command; set custom.speced.test to run tests"))
    }
    let run_one = {|t|
        let run = ($cmd | str replace --all "{test}" $t.name | str replace --all "{file}" $t.file)
        let r = (^nu -c $run | complete)
        if $r.exit_code == 0 { [] } else {
            $named | where name == $t.name and file == $t.file | each {|n|
                problem error $n.id $"test fails: ($run)"
            }
        }
    }
    # Tests that share files or folders fail when they run together, so
    # they run in parallel only when custom.speced.parallel is true.
    let parallel = (^bd config get custom.speced.parallel --json | from json
        | get -o value | default "") == "true"
    let todo = ($named | where { test-exists $in } | select file name | uniq)
    let failed = if $parallel {
        $todo | par-each $run_one | flatten
    } else {
        $todo | each $run_one | flatten
    }
    $missing | append $failed
}

def lint [tests: bool] {
    let items = (load-items)
    let found = ([
        (check-kinds $items)
        (check-pinned $items)
        (check-ids $items)
        (check-links $items)
        (check-closed-cites $items)
        (check-invariants $items)
        (check-findings $items)
        (check-spec-ids $items)
        (check-conditions)
        (if $tests { check-tests $items } else { [] })
    ] | flatten)
    $found | sort-by level id
}

def main [
    --tests   # also check that each named test exists and passes
    --hook    # read a Claude Code hook payload; lint after bd changes
] {
    let payload = if $hook { $in } else { null }
    if $hook {
        let cmd = ($payload | from json | get -o tool_input.command | default "")
        if $cmd !~ '\bbd\s+(create|dep|update|close|supersede)\b' { exit 0 }
    }
    cd (^git rev-parse --show-toplevel | str trim)
    let found = (lint $tests)
    let errors = ($found | where level == error | length)
    let warnings = ($found | where level == warning | length)
    let text = ($found
        | each {|p| $"($p.level) ($p.id): ($p.text)" }
        | append $"speced-lint: ($errors) errors, ($warnings) warnings"
        | str join "\n")
    if $hook {
        if $errors > 0 {
            print -e $text
            exit 2
        }
        exit 0
    }
    print $text
    if $errors > 0 { exit 1 }
}
