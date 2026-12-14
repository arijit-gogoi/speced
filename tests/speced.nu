# Tests of speced. Each test proves one invariant of the spec.
#
#   nu tests/speced.nu            run every test
#   nu tests/speced.nu <name>     run one test
#
# Tests that need Beads make a scratch repo in the temp folder and remove it
# afterwards. Each one takes about 20 seconds, most of it for `bd init`.
# The tests run in parallel.

const ROOT = path self ../
const LINT = path self ../.beads/scripts/speced-lint.nu
const INSTALL = path self ../.beads/scripts/speced-install.nu
const FORMULAS = path self ../.beads/formulas

def check [ok: bool, text: string] {
    if not $ok { error make {msg: $text} }
}

def has [text: string, part: string, where: string] {
    check ($text | str contains $part) $"($where) does not contain: ($part)"
}

# Run bd and fail on a nonzero exit code.
def --wrapped bd-ok [...args: string] {
    let r = (^bd ...$args | complete)
    check ($r.exit_code == 0) $"bd ($args | str join ' ') failed: ($r.stdout)($r.stderr)"
    $r.stdout
}

def temp-root [] {
    $env.TEMP? | default ($env.TMPDIR? | default "/tmp")
}

# Run a closure inside a new scratch repo with Beads and the speced kinds.
def scratch [body: closure] {
    let dir = (temp-root | path join $"($env.SPECED_TEST_RUN)-(random chars --length 8)")
    mkdir $dir
    let result = (try {
        cd $dir
        ^git init -q
        bd-ok init --prefix sx --non-interactive --quiet
        bd-ok config set types.custom "goal,constraint,interface,finding,invariant,principle"
        do $body
        null
    } catch {|e| $e.msg })
    cd $ROOT
    # Dolt may hold a file for a moment after bd exits, so try a few times.
    for _ in 1..10 {
        if not ($dir | path exists) { break }
        try { rm -rf $dir }
        if ($dir | path exists) { sleep 500ms }
    }
    if $result != null { error make {msg: $result} }
}

def formula [name: string] {
    open --raw ($FORMULAS | path join $"($name).formula.toml") | from toml
}

def step [f, id: string] {
    let s = ($f.steps | where id == $id)
    check (not ($s | is-empty)) $"no step ($id)"
    $s | first
}

def needs [f, id: string] {
    step $f $id | get -o needs | default []
}

# The files that speced-install copies, as paths below the root.
const INSTALLED = [
    .beads/PRIME.md
    .beads/formulas/se-build.formula.toml
    .beads/formulas/se-review.formula.toml
    .beads/formulas/se-spec.formula.toml
    .beads/formulas/se-spike.formula.toml
    .beads/scripts/speced-install.nu
    .beads/scripts/speced-lint.nu
    .beads/scripts/speced-view.nu
]

def --wrapped git-ok [dir: path, ...args: string] {
    let r = (^git -C $dir -c user.name=test -c user.email=test@example.com ...$args | complete)
    check ($r.exit_code == 0) $"git ($args | str join ' ') failed: ($r.stdout)($r.stderr)"
    $r.stdout | str trim
}

# Run a closure with two new folders: a git repo that holds a committed
# copy of the speced files, as the source, and an empty project.
def with-source [body: closure] {
    let dir = (temp-root | path join $"($env.SPECED_TEST_RUN)-(random chars --length 8)")
    let src = ($dir | path join source)
    let proj = ($dir | path join project)
    mkdir $proj
    let result = (try {
        for f in $INSTALLED {
            mkdir ($src | path join $f | path dirname)
            cp ($ROOT | path join $f) ($src | path join $f)
        }
        git-ok $src init -q
        git-ok $src add .
        git-ok $src commit -q -m source
        cd $proj
        do $body $src $proj
        null
    } catch {|e| $e.msg })
    cd $ROOT
    # Dolt may hold a file for a moment after bd exits, so try a few times.
    for _ in 1..10 {
        if not ($dir | path exists) { break }
        try { rm -rf $dir }
        if ($dir | path exists) { sleep 500ms }
    }
    if $result != null { error make {msg: $result} }
}

def --wrapped install [proj: path, src: path, ...flags: string] {
    ^nu $INSTALL $proj --from $src ...$flags | complete
}

# Every file of a project that git does not ignore, with a hash of its
# content, and the settings that speced-install may write.
def snapshot [proj: path] {
    let files = (git-ok $proj ls-files -co --exclude-standard | lines | sort
        | each {|f| {name: $f, hash: (open --raw ($proj | path join $f) | hash sha256)} })
    {files: $files, kinds: (bd-ok config get types.custom --json)}
}

def count [text: string, part: string] {
    ($text | split row $part | length) - 1
}

def tests [] {
    {
        # speced-v32
        v32_cavekit_has_every_part: {||
            let text = (open --raw ($ROOT | path join docs/cavekit.md))
            let rows = ($text | lines | where { $in starts-with "| " })
            for s in [G C I R V T B] {
                check ($rows | any { $in starts-with $"| §($s)" }) $"no row for §($s)"
            }
            for k in [spec build check deepen grill research review backprop caveman] {
                check ($rows | any { $in =~ $"^\\| [^|]*`($k)`" }) $"no row for the skill ($k)"
            }
        }

        # speced-v33
        v33_slice_holds_what_task_cites: {||
            scratch {||
                bd-ok create Epic --id sx-e1 -t epic
                bd-ok create "Task rule" --id sx-v1 -t invariant --status pinned -d "full text of the rule"
                bd-ok create "Other rule" --id sx-v2 -t invariant --status pinned -d other
                bd-ok create "Epic rule" --id sx-v3 -t invariant --status pinned -d epic
                bd-ok create Surface --id sx-i1 -t interface --status pinned -d surface
                bd-ok create Question --id sx-s1 -t spike
                bd-ok dep add sx-e1 sx-v3 -t validates
                bd-ok create Task --id sx-t1 -d task --deps "parent-child:sx-e1,validates:sx-v1,tracks:sx-i1"
                bd-ok dep add sx-t1 sx-s1
                let out = (bd-ok show sx-t1 --json)
                let ids = ($out | from json | first | get dependencies | get id | sort)
                check ($ids == [sx-e1 sx-i1 sx-s1 sx-v1]) $"slice holds ($ids)"
                has $out "full text of the rule" "the slice"
                check (not ($out | str contains sx-v2)) "the slice holds an item that the task does not cite"
                check (not ($out | str contains sx-v3)) "the slice holds what the epic cites"
            }
        }

        # speced-v34
        v34_pinned_kinds_not_ready: {||
            scratch {||
                for k in [goal constraint interface finding invariant principle] {
                    bd-ok create $"A ($k)" -t $k --status pinned -d $k
                }
                bd-ok create Task --id sx-t1 -d task
                let ready = (bd-ok ready --json | from json)
                check ("sx-t1" in ($ready | get id)) "the open task is not ready"
                let kinds = ($ready | get issue_type)
                for k in [goal constraint interface finding invariant principle] {
                    check ($k not-in $kinds) $"a ($k) is in bd ready"
                }
            }
        }

        # speced-v35
        v35_build_gates_the_task_until_proven: {||
            let f = (formula se-build)
            check ("approve" in (needs $f build)) "build does not wait for approve"
            check ("build" in (needs $f prove)) "prove does not wait for build"
            check ("prove" in (needs $f close)) "close does not wait for prove"
            let build = (step $f build).description
            has $build 'bd gate create --blocks {{task}}' "build"
            let claim = ($build | str index-of 'bd update {{task}} --claim')
            let gate = ($build | str index-of 'bd gate create')
            check ($claim >= 0 and $claim < $gate) "build makes the gate before the claim"
            let close = (step $f close).description
            has $close 'bd gate resolve <gate> --reason "<tests>, <commit>"' "close"
            has $close 'only if you saw every named' "close"
            has $close '--reason "not proven: <why>"' "close"
        }

        # speced-v37
        v37_lint_finds_work_citing_a_replaced_item: {||
            scratch {||
                bd-ok create Old --id sx-v1 -t invariant --status pinned -d old
                bd-ok create New --id sx-v2 -t invariant --status pinned -d new
                bd-ok create Task --id sx-t1 -d task --deps "validates:sx-v1"
                bd-ok supersede sx-v1 --with sx-v2
                let r = (^nu $LINT | complete)
                check ($r.exit_code == 1) $"lint exits with ($r.exit_code)"
                has $r.stdout "error sx-t1: cites the closed item sx-v1" "lint"
                bd-ok dep remove sx-t1 sx-v1
                bd-ok dep add sx-t1 sx-v2 -t validates
                let r = (^nu $LINT | complete)
                check ($r.exit_code == 0) $"lint exits with ($r.exit_code) after the move: ($r.stdout)"
            }
        }

        # speced-v40
        v40_build_writes_only_tasks_and_gates: {||
            let f = (formula se-build)
            has (step $f build).description "In the spec, change only tasks and gates." "build"
            let text = ($f.steps | get description | str join "\n")
            # Commands that write a spec item. Reading one is allowed.
            for bad in ["bd supersede" "-t invariant" "-t interface" "-t goal"
                        "-t constraint" "-t finding" "--acceptance" "bd dep remove"] {
                check (not ($text | str contains $bad)) $"se-build contains: ($bad)"
            }
        }

        # speced-v41
        v41_used_id_is_refused: {||
            scratch {||
                bd-ok create Old --id sx-v1 -t invariant --status pinned -d old
                bd-ok close sx-v1 --force --reason dropped
                let r = (^bd create Again --id sx-v1 -t invariant --status pinned -d again | complete)
                check ($r.exit_code != 0) "bd create took an ID that was used before"
            }
        }

        # speced-v42
        v42_lint_reports_errors_and_changes_nothing: {||
            scratch {||
                bd-ok create Open --id sx-i1 -t interface -d open
                bd-ok create "Wrong letter" --id sx-i2 -t invariant --status pinned -d wrong
                bd-ok create Surface --id sx-i3 -t interface --status pinned -d surface
                bd-ok create Bug --id sx-b1 -t bug -d bug
                bd-ok dep add sx-b1 sx-i3 -t tracks
                bd-ok create Rule --id sx-v1 -t invariant --status pinned -d rule
                bd-ok create Task --id sx-t1 -d task --deps "validates:sx-v1"
                bd-ok close sx-v1 --force --reason dropped
                bd-ok create Background --id sx-t2 -d task --spec-id docs/missing.md
                bd-ok create Untested --id sx-v2 -t invariant --status pinned -d untested
                bd-ok create Reviewed --id sx-v3 -t invariant --status pinned -d reviewed --acceptance "manual: se-review checks it"
                mkdir .beads/formulas
                [
                    'formula = "sx"'
                    '[vars.subject]'
                    'enum = ["a", "b"]'
                    '[[steps]]'
                    'id = "one"'
                    'title = "One"'
                    'condition = "{{subject}} == nope"'
                ] | str join "\n" | save .beads/formulas/sx.formula.toml
                let before = (bd-ok --readonly export)
                let r = (^nu $LINT | complete)
                let after = (bd-ok --readonly export)
                check ($r.exit_code == 1) $"lint exits with ($r.exit_code)"
                for e in [
                    "error sx-i1: interface has status open, not pinned"
                    "error sx-i2: invariant needs an ID that ends in -v<number>"
                    "error sx-b1: link not allowed: bug tracks interface sx-i3"
                    "error sx-t1: cites the closed item sx-v1"
                    "error sx-t2: spec_id names a missing file: docs/missing.md"
                    "error sx.formula.toml: step one: nope is not a value of subject"
                ] { has $r.stdout $e "lint" }
                has $r.stdout "warning sx-v2: invariant names no test" "lint"
                check (not ($r.stdout | str contains "sx-v3")) "lint warns about a manual invariant"
                check ($before == $after) "lint changed the items"
                let hook = ('{"tool_input":{"command":"bd create x"}}'
                    | ^nu --stdin $LINT --hook | complete)
                check ($hook.exit_code == 2) $"the hook exits with ($hook.exit_code)"
                has $hook.stderr "error sx-i1" "the hook"
                let other = ('{"tool_input":{"command":"ls"}}'
                    | ^nu --stdin $LINT --hook | complete)
                check ($other.exit_code == 0) "the hook does not ignore a command other than bd"
            }
        }

        # speced-v43
        v43_only_three_changes_wait: {||
            let approve = ((step (formula se-spec) approve).description | str replace --all "\n" " ")
            has $approve "Only three changes wait for the user: a change to a goal, a constraint or a principle," "se-spec approve"
            has $approve "a change to the text of an existing invariant, and a dropped interface." "se-spec approve"
            has $approve "merged and deepened interfaces do not wait." "se-spec approve"
            has $approve "speced-view.nu --graph <id> --open" "se-spec approve"
            let review = (open --raw ($FORMULAS | path join se-review.formula.toml))
            has $review "It waits for the user only if an interface is dropped." "se-review"
            let prime = (open --raw ($ROOT | path join .beads/PRIME.md))
            has $prime "Only three changes wait for the user" "PRIME.md"
            has ($prime | str replace --all "\n" " ") "a change to a goal, a constraint or a principle," "PRIME.md"
        }

        # speced-v50
        v50_lint_principle_links: {||
            scratch {||
                bd-ok create Rule --id sx-p1 -t principle --status pinned -d rule
                bd-ok create Old --id sx-p2 -t principle --status pinned -d old
                bd-ok create New --id sx-p3 -t principle --status pinned -d new
                bd-ok create Open --id sx-p4 -t principle -d open
                bd-ok create "Wrong letter" --id sx-v9 -t principle --status pinned -d wrong
                bd-ok create Break --id sx-d1 -t decision -d break
                bd-ok dep add sx-d1 sx-p1 -t tracks
                bd-ok create "Old break" --id sx-d2 -t decision -d "old break"
                bd-ok dep add sx-d2 sx-p2 -t tracks
                bd-ok supersede sx-p2 --with sx-p3
                bd-ok create Task --id sx-t1 -d task
                bd-ok dep add sx-t1 sx-p1 -t tracks
                let r = (^nu $LINT | complete)
                check ($r.exit_code == 1) $"lint exits with ($r.exit_code)"
                for e in [
                    "error sx-t1: link not allowed: task tracks principle sx-p1"
                    "error sx-p4: principle has status open, not pinned"
                    "error sx-v9: principle needs an ID that ends in -p<number>"
                    "error sx-d2: cites the closed item sx-p2"
                ] { has $r.stdout $e "lint" }
                for ok in ["sx-d1" "sx-p1:" "sx-p2:" "sx-p3"] {
                    check (not ($r.stdout | str contains $ok)) $"lint reports ($ok): ($r.stdout)"
                }
                check (not ($r.stdout | str contains "not a kind of speced")) "lint does not know the kind principle"
            }
        }

        # speced-v51
        v51_principles_in_prime_and_formulas: {||
            let list = "bd list --type principle --status pinned"
            let prime = (open --raw ($ROOT | path join .beads/PRIME.md))
            let start = ($prime | split row "## Kinds" | first)
            has $start $list "Start here of PRIME.md"
            has $prime "| `principle` | p |" "the kinds of PRIME.md"
            has $prime "bd dep add <decision> <principle> -t tracks" "the links of PRIME.md"
            has (step (formula se-build) plan).description $list "se-build plan"
            # A break is a risk that se-review records, not se-build.
            has ($prime | str replace --all "\n  " " ") "Record the break as a risk that also tracks the principle" "PRIME.md"
            let plan = ((step (formula se-build) plan).description | str replace --all --regex '\s+' ' ')
            has $plan "breaks, and why. Do not record the break here: run `se-review` with `subject=plan`" "se-build plan"
            let review = (formula se-review)
            has (step $review read).description "--type principle" "se-review read"
            for s in [compare-code deepen-module] {
                has (step $review $s).description "principle" $"se-review ($s)"
            }
            let write = (step (formula se-spec) write).description
            has ($write | str replace --all "\n" "") "finding,invariant,principle" "se-spec write"
        }

        # speced-v45
        v45_install_copies_and_stamps: {||
            with-source {|src, proj|
                let r = (install $proj $src)
                check ($r.exit_code == 0) $"install exits with ($r.exit_code): ($r.stdout)($r.stderr)"
                for f in $INSTALLED {
                    let got = ($proj | path join $f)
                    check ($got | path exists) $"($f) was not copied"
                    check ((open --raw $got) == (open --raw ($ROOT | path join $f))) $"($f) differs from the source"
                    has $r.stdout $"changed ($f)" "install"
                }
                let commit = (git-ok $src rev-parse HEAD)
                let stamp = (open --raw ($proj | path join .beads/speced-version) | str trim)
                check ($stamp == $commit) $"the stamp is ($stamp), the source is at ($commit)"
                # What speced-i19 adds to a project that had no database.
                has $r.stdout "created the Beads database" "install"
                let kinds = (bd-ok config get types.custom --json | from json | get value)
                check ($kinds == "goal,constraint,interface,finding,invariant,principle") $"types.custom is ($kinds)"
                let hooks = (git-ok $proj rev-parse --git-path hooks)
                has (open --raw ($proj | path join $hooks | path join pre-push)) "speced-lint.nu --tests" "pre-push"
                let settings = (open --raw ($proj | path join .claude/settings.json))
                has $settings "bd prime --hook-json" "settings.json"
                has $settings "speced-lint.nu" "settings.json"
                check (not ($proj | path join AGENTS.md | path exists)) "install made AGENTS.md"
                check (not ($proj | path join CLAUDE.md | path exists)) "install made CLAUDE.md"
            }
        }

        # speced-v46
        v46_install_keeps_what_the_project_owns: {||
            with-source {|src, proj|
                git-ok $proj init -q
                bd-ok init --prefix sx --skip-agents --non-interactive --quiet
                bd-ok config set types.custom "widget,goal"
                bd-ok config set custom.speced.test "echo {test}"
                bd-ok create Goal --id sx-g1 -t goal --status pinned -d goal
                bd-ok create Task --id sx-t1 -d task
                "mine\n" | save CLAUDE.md
                "mine\n" | save AGENTS.md
                let pre_push = ($proj | path join (git-ok $proj rev-parse --git-path hooks) | path join pre-push)
                let own_hook = (open --raw $pre_push)
                has $own_hook "BEGIN BEADS INTEGRATION" "the pre-push hook of bd init"
                "echo foreign\n" | save --append $pre_push
                mkdir .claude
                {
                    permissions: {allow: ["Bash(ls)"]}
                    hooks: {PostToolUse: [{matcher: "Edit", hooks: [{type: "command", command: "echo foreign"}]}]}
                } | to json | save .claude/settings.json
                let before = (bd-ok --readonly export)

                let r = (install $proj $src)
                check ($r.exit_code == 0) $"install exits with ($r.exit_code): ($r.stdout)($r.stderr)"

                check ((bd-ok --readonly export) == $before) "install changed the items"
                let kinds = (bd-ok config get types.custom --json | from json | get value)
                check ($kinds == "widget,goal,constraint,interface,finding,invariant,principle") $"types.custom is ($kinds)"
                let test = (bd-ok config get custom.speced.test --json | from json | get value)
                check ($test == "echo {test}") $"custom.speced.test is ($test)"
                check ((open --raw CLAUDE.md) == "mine\n") "install changed CLAUDE.md"
                check ((open --raw AGENTS.md) == "mine\n") "install changed AGENTS.md"
                let hook = (open --raw $pre_push)
                check ($hook starts-with ($own_hook + "echo foreign\n")) "install changed the lines of the pre-push hook"
                has $hook "speced-lint.nu --tests" "pre-push"
                let settings = (open .claude/settings.json)
                check ($settings.permissions.allow == ["Bash(ls)"]) "install changed the permissions"
                let post = ($settings.hooks.PostToolUse | each { $in.hooks.command } | flatten)
                check ($post == ["echo foreign"
                    "nu --stdin \"$CLAUDE_PROJECT_DIR/.beads/scripts/speced-lint.nu\" --hook"]) $"PostToolUse runs ($post)"
                let start = ($settings.hooks.SessionStart | each { $in.hooks.command } | flatten)
                check ($start == ["bd prime --hook-json"]) $"SessionStart runs ($start)"
            }
        }

        # speced-v47
        v47_install_twice_changes_nothing: {||
            with-source {|src, proj|
                let r = (install $proj $src)
                check ($r.exit_code == 0) $"install exits with ($r.exit_code): ($r.stdout)($r.stderr)"
                let before = (snapshot $proj)
                let r = (install $proj $src)
                check ($r.exit_code == 0) $"the second install exits with ($r.exit_code): ($r.stdout)($r.stderr)"
                check ($r.stdout | lines | all { not ($in starts-with "changed") }) $"the second install says: ($r.stdout)"
                has $r.stdout "up to date" "the second install"
                check ((snapshot $proj) == $before) "the second install changed a file or a setting"
                let hooks = (git-ok $proj rev-parse --git-path hooks)
                let pre_push = (open --raw ($proj | path join $hooks | path join pre-push))
                check ((count $pre_push "# speced:") == 1) "pre-push holds the speced lines twice"
                let settings = (open --raw ($proj | path join .claude/settings.json))
                check ((count $settings "bd prime --hook-json") == 1) "settings.json holds the bd prime hook twice"
                check ((count $settings "speced-lint.nu") == 1) "settings.json holds the speced-lint hook twice"
            }
        }

        # speced-v48
        v48_check_reports_an_old_copy: {||
            with-source {|src, proj|
                # No stamp: exit 1, and not even a database is made.
                let r = (install $proj $src --check)
                check ($r.exit_code == 1) $"--check without a stamp exits with ($r.exit_code): ($r.stdout)($r.stderr)"
                has $r.stdout "project: none" "--check"
                check (ls -a $proj | is-empty) "--check made a file in an empty project"

                let r = (install $proj $src)
                check ($r.exit_code == 0) $"install exits with ($r.exit_code): ($r.stdout)($r.stderr)"
                let old = (git-ok $src rev-parse HEAD)
                let r = (install $proj $src --check)
                check ($r.exit_code == 0) $"--check after an install exits with ($r.exit_code): ($r.stdout)"

                "\nA newer line.\n" | save --append ($src | path join .beads/PRIME.md)
                git-ok $src commit -q -a -m newer
                let new = (git-ok $src rev-parse HEAD)
                let before = (snapshot $proj)
                let r = (install $proj $src --check)
                check ($r.exit_code == 1) $"--check on an old copy exits with ($r.exit_code): ($r.stdout)"
                has $r.stdout $"project: ($old)" "--check"
                has $r.stdout $"source:  ($new)" "--check"
                check ((snapshot $proj) == $before) "--check changed a file or a setting"
            }
        }

        # speced-v52
        v52_old_copy_installs_like_the_new_one: {||
            with-source {|src, proj|
                # An old copy of the script: it knows one kind less, and
                # it is the copy that runs the update.
                let old = ($proj | path dirname | path join old-install.nu)
                open --raw $INSTALL
                | str replace " invariant principle]" " invariant]"
                | save $old
                check ((open --raw $old) != (open --raw $INSTALL)) "the old copy equals the new one"
                let r = (^nu $old $proj --from $src | complete)
                check ($r.exit_code == 0) $"the old copy exits with ($r.exit_code): ($r.stdout)($r.stderr)"
                let kinds = (bd-ok config get types.custom --json | from json | get value)
                check ($kinds == "goal,constraint,interface,finding,invariant,principle") $"types.custom is ($kinds)"
                let stamp = (open --raw ($proj | path join .beads/speced-version) | str trim)
                check ($stamp == (git-ok $src rev-parse HEAD)) $"the stamp is ($stamp)"
                has $r.stdout "speced is at" "the old copy"
                let again = (install $proj $src)
                has $again.stdout "up to date" "an install after the old copy"
            }
        }

        # speced-v49
        v49_install_with_hooks_outside_the_project: {||
            with-source {|src, proj|
                let hooks = ($proj | path dirname | path join hooks)
                mkdir $hooks
                git-ok $proj init -q
                # bd init sets core.hooksPath itself, so change it afterwards.
                bd-ok init --prefix sx --skip-agents --non-interactive --quiet
                git-ok $proj config core.hooksPath $hooks
                let r = (install $proj $src)
                check ($r.exit_code == 0) $"install exits with ($r.exit_code): ($r.stdout)($r.stderr)"
                has (open --raw ($hooks | path join pre-push)) "speced-lint.nu --tests" "pre-push"
                has $r.stdout "pre-push" "install"
                let stamp = (open --raw ($proj | path join .beads/speced-version) | str trim)
                check ($stamp == (git-ok $src rev-parse HEAD)) $"the stamp is ($stamp)"
            }
        }
    }
}

def main [name?: string] {
    $env.SPECED_TEST_RUN = $"speced-test-(random chars --length 6)"
    let all = (tests)
    let names = if $name == null { $all | columns } else {
        if $name not-in ($all | columns) {
            print -e $"no test named ($name)"
            exit 1
        }
        [$name]
    }
    # Each test has its own scratch repo, so they run in parallel.
    let failed = ($names | par-each --keep-order {|n|
        let err = (try { do ($all | get $n); null } catch {|e| $e.msg })
        if $err == null {
            print $"ok   ($n)"
            null
        } else {
            print $"FAIL ($n): ($err)"
            $n
        }
    } | compact)
    # On Windows, a folder that a parallel test was still in may stay
    # behind empty. Remove what this run left.
    for d in (glob ((temp-root | str replace --all '\' '/') + $"/($env.SPECED_TEST_RUN)-*")) {
        try { rm -rf $d }
    }
    if not ($failed | is-empty) { exit 1 }
}
