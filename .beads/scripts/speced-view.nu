# speced-view: print the whole spec as one Markdown document.
#
#   nu .beads/scripts/speced-view.nu            print to the terminal
#   nu .beads/scripts/speced-view.nu | save -f /tmp/spec.md
#
# Beads stays the only source. Do not commit the output.

const SECTIONS = [
    [kind, heading];
    [goal, Goal]
    [constraint, Constraints]
    [interface, Interfaces]
    [finding, Findings]
    [invariant, Invariants]
]

def load-items [] {
    ^bd --readonly export
    | lines
    | where ($it | str trim) != ""
    | each { from json }
    | where { ($in | get -o _type | default issue) == issue }
    | where { not ($in.id | str contains "-wisp-") }
}

# The items that link to an item, with the type of the link.
def cited-by [items, id: string] {
    $items | where status != closed | each {|it|
        $it | get -o dependencies | default []
        | where depends_on_id == $id
        | each {|d| $"($it.id) \(($d.type)\)" }
    } | flatten
}

def section [items, kind: string, heading: string] {
    let rows = ($items | where issue_type == $kind | where status == pinned
        | sort-by --natural id)
    if ($rows | is-empty) { return [] }
    let body = ($rows | each {|it|
        let acc = ($it | get -o acceptance_criteria | default "")
        let cites = (cited-by $items $it.id)
        [
            $"### ($it.id): ($it.title)"
            ""
            ($it | get -o description | default "")
            (if $acc != "" { $"\nTests: ($acc)" } else { null })
            (if ($it | get -o spec_id | default "") != "" {
                $"\nBackground: ($it.spec_id)"
            } else { null })
            (if ($cites | is-empty) { null } else {
                $"\nCited by: ($cites | str join ', ')"
            })
            ""
        ] | compact | str join "\n"
    })
    [$"## ($heading)" ""] ++ $body
}

def risks [items] {
    let rows = ($items
        | where issue_type == decision
        | where { "risk" in ($in | get -o labels | default []) }
        | sort-by --natural id)
    if ($rows | is-empty) { return [] }
    let body = ($rows | each {|it|
        let state = if $it.status == closed {
            $"settled: ($it | get -o close_reason | default '')"
        } else { "open" }
        $"- ($it.id): ($it.title) \(($state)\)"
    })
    ["## Risks" ""] ++ $body ++ [""]
}

def main [] {
    cd (^git rev-parse --show-toplevel | str trim)
    let items = (load-items)
    let name = (pwd | path basename)
    let parts = ($SECTIONS | each {|s| section $items $s.kind $s.heading }
        | flatten)
    [$"# Spec of ($name)" "" $"Made by speced-view from Beads on (date now | format date '%Y-%m-%d'). Do not edit or commit it." ""]
    | append $parts
    | append (risks $items)
    | str join "\n"
    | print
}
