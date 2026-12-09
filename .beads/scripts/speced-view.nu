# speced-view: print the whole spec as one Markdown document.
#
#   nu .beads/scripts/speced-view.nu            print to the terminal
#   nu .beads/scripts/speced-view.nu | save -f /tmp/spec.md
#   nu .beads/scripts/speced-view.nu --graph <id> | save -f /tmp/<id>.svg
#   nu .beads/scripts/speced-view.nu --graph <id> --open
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

# Fill colors of the boxes, by kind. Other kinds are grey.
const KIND_COLOR = {
    goal: "#f5e6c8"
    constraint: "#f3d1d1"
    interface: "#cfe3f7"
    finding: "#e2d9f3"
    invariant: "#d4ecd9"
    epic: "#fff6d5"
    task: "#ffffff"
    bug: "#ffe0cc"
    spike: "#e8f4f4"
    decision: "#fbe3f0"
}
const BOX_W = 300
const BOX_H = 44
const ROW = 58
const GAP = 150
const TOP = 70
const LEFT = 20
const MAX_FAN = 12

def esc [] {
    $in | str replace --all "&" "&amp;" | str replace --all "<" "&lt;"
    | str replace --all ">" "&gt;" | str replace --all '"' "&quot;"
    | str replace --all "'" "&apos;"
}

def clip [n: int] {
    let s = $in
    if ($s | str length) > $n {
        ($s | str substring 0..<($n - 1)) + "…"
    } else { $s }
}

def box [it, x: int, y: int] {
    let closed = $it.status == closed
    let fill = if $closed { "#f4f4f4" } else {
        $KIND_COLOR | get -o $it.issue_type | default "#eeeeee"
    }
    let dash = if $closed { " stroke-dasharray='5 3'" } else { "" }
    let ink = if $closed { "#888888" } else { "#222222" }
    let head = ($"($it.id) · ($it.issue_type) · ($it.status)" | esc)
    let title = ($it.title | clip 44 | esc)
    [
        $"<g><title>($it.id): ($it.title | esc)</title>"
        $"<rect x='($x)' y='($y)' width='($BOX_W)' height='($BOX_H)' rx='6' fill='($fill)' stroke='#555555'($dash)/>"
        $"<text x='($x + 10)' y='($y + 17)' font-weight='bold' fill='($ink)'>($head)</text>"
        $"<text x='($x + 10)' y='($y + 34)' fill='($ink)'>($title)</text></g>"
    ] | str join "\n"
}

# An arrow from the item that has the link to the item it points to.
# The label sits at the fraction `at` of the way, where the arrows part.
def edge [fx: int, fy: int, tx: int, ty: int, label: string, at: float] {
    let mx = (($fx + $tx) // 2)
    let lx = ($fx + ($tx - $fx) * $at | math round)
    let ly = ($fy + ($ty - $fy) * $at | math round)
    [
        $"<path d='M ($fx) ($fy) C ($mx) ($fy), ($mx) ($ty), ($tx) ($ty)' fill='none' stroke='#777777' marker-end='url\(#arrow\)'/>"
        $"<text x='($lx)' y='($ly - 5)' text-anchor='middle' font-size='11' fill='#333333' stroke='#ffffff' stroke-width='3' paint-order='stroke'>($label | esc)</text>"
    ] | str join "\n"
}

# The y of row i in a column of n boxes, centered in a column of rows.
def row-y [rows: int, n: int, i: int] {
    $TOP + (($rows - $n) * $ROW // 2) + $i * $ROW
}

# An SVG of one item, the items that link to it, and what else they
# link to. Closed items have a dashed border.
def graph [items, id: string] {
    let found = ($items | where id == $id)
    if ($found | is-empty) { error make {msg: $"no item ($id)"} }
    let me = ($found | first)
    let linked = ($items | each {|it|
        let ds = ($it | get -o dependencies | default []
            | where depends_on_id == $id)
        if ($ds | is-empty) { null } else {
            $it | insert link ($ds | get type | uniq | str join ", ")
        }
    } | compact)
    let citers = (($linked | where status != closed | sort-by --natural id)
        ++ ($linked | where status == closed | sort-by --natural id))
    # The second column shows only items that are not in the first, and
    # only when the first is small enough to read.
    let ids = ($items | get id)
    let shown = ($citers | get -o id | default [] | append $id)
    let wide = ($citers | length) > $MAX_FAN
    let others = (if $wide { [] } else { $citers } | each {|c|
        $c | get -o dependencies | default []
        | where depends_on_id not-in $shown
        | where depends_on_id in $ids
        | each {|d| {from: $c.id, to: $d.depends_on_id, type: $d.type} }
    } | flatten)
    let col2 = ($others | get -o to | default [] | uniq | each {|t|
        $items | where id == $t | first
    } | sort-by --natural id)
    let n1 = ($citers | length)
    let n2 = ($col2 | length)
    let rows = ([$n1 $n2 1] | math max)
    let x0 = $LEFT
    let x1 = $x0 + $BOX_W + $GAP
    let x2 = $x1 + $BOX_W + $GAP
    let right = if $n2 > 0 { $x2 } else if $n1 > 0 { $x1 } else { $x0 }
    let width = ([($right + $BOX_W + $LEFT) 1000] | math max)
    let height = $TOP + $rows * $ROW + 10
    let y0 = (row-y $rows 1 0)
    let y1 = ($citers | enumerate | reduce -f {} {|e, acc|
        $acc | insert $e.item.id (row-y $rows $n1 $e.index)
    })
    let y2 = ($col2 | enumerate | reduce -f {} {|e, acc|
        $acc | insert $e.item.id (row-y $rows $n2 $e.index)
    })
    let open = ($citers | where status != closed | length)
    let mid = $BOX_H // 2
    let edges1 = ($citers | each {|c|
        let y = ($y1 | get $c.id)
        edge $x1 ($y + $mid) ($x0 + $BOX_W) ($y0 + $mid) $c.link 0.3
    })
    let edges2 = ($others | each {|o|
        edge ($x1 + $BOX_W) (($y1 | get $o.from) + $mid) $x2 (($y2 | get $o.to) + $mid) $o.type 0.8
    })
    let boxes = ([(box $me $x0 $y0)]
        ++ ($citers | each {|c| box $c $x1 ($y1 | get $c.id) })
        ++ ($col2 | each {|c| box $c $x2 ($y2 | get $c.id) }))
    let caption = ($"($me.id): ($me.title)" | clip 90 | esc)
    let count = if $n1 == 0 { "Nothing links to it." } else if $n1 == 1 {
        $"1 item links to it, ($open) of them open."
    } else { $"($n1) items link to it, ($open) of them open." }
    let sub = $"($count) Arrows point from an item to what it links to. Closed items are dashed.(if $wide { $' Over ($MAX_FAN) items, so what they link to is left out.' } else { '' })"
    [
        $"<svg xmlns='http://www.w3.org/2000/svg' width='($width)' height='($height)' viewBox='0 0 ($width) ($height)' font-family='Segoe UI, Helvetica, Arial, sans-serif' font-size='12'>"
        "<defs><marker id='arrow' viewBox='0 0 10 10' refX='10' refY='5' markerWidth='7' markerHeight='7' orient='auto'><path d='M 0 0 L 10 5 L 0 10 z' fill='#777777'/></marker></defs>"
        "<rect width='100%' height='100%' fill='#ffffff'/>"
        $"<text x='($LEFT)' y='26' font-size='16' font-weight='bold' fill='#222222'>($caption)</text>"
        $"<text x='($LEFT)' y='46' fill='#555555'>($sub | esc)</text>"
    ] ++ $edges1 ++ $edges2 ++ $boxes ++ ["</svg>"]
    | str join "\n"
}

# --graph <id> prints an SVG of the item and what links to it, instead.
# With --open, it saves the SVG in the temp folder and opens it.
def main [--graph: string, --open] {
    cd (^git rev-parse --show-toplevel | str trim)
    let items = (load-items)
    if $graph != null {
        let svg = (graph $items $graph)
        if $open {
            let tmp = ($env.TEMP? | default ($env.TMPDIR? | default "/tmp"))
            let file = ($tmp | path join $"($graph).svg")
            $svg | save -f $file
            start $file
            print $file
        } else {
            $svg | print
        }
        return
    }
    let name = (pwd | path basename)
    let parts = ($SECTIONS | each {|s| section $items $s.kind $s.heading }
        | flatten)
    [$"# Spec of ($name)" "" $"Made by speced-view from Beads on (date now | format date '%Y-%m-%d'). Do not edit or commit it." ""]
    | append $parts
    | append (risks $items)
    | str join "\n"
    | print
}
