# speced-view: print the whole spec as one Markdown document.
#
#   nu .beads/scripts/speced-view.nu            print to the terminal
#   nu .beads/scripts/speced-view.nu | save -f /tmp/spec.md
#   nu .beads/scripts/speced-view.nu --open    as HTML, in the browser
#   nu .beads/scripts/speced-view.nu --graph <id> | save -f /tmp/<id>.svg
#   nu .beads/scripts/speced-view.nu --graph <id> --open
#
# Beads stays the only source. Do not commit the output.

const SECTIONS = [
    [kind, heading];
    [goal, Goal]
    [constraint, Constraints]
    [principle, Principles]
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
    goal: "#3d3520"
    constraint: "#402626"
    principle: "#2f3a1e"
    interface: "#1f3347"
    finding: "#332b47"
    invariant: "#213a28"
    epic: "#3d3a1e"
    task: "#2a2d32"
    bug: "#42291b"
    spike: "#1e3838"
    decision: "#3e2335"
}
# Border colors, by kind. The theme is dark.
const KIND_EDGE = {
    goal: "#d9b45a"
    constraint: "#e06c6c"
    principle: "#b5d65e"
    interface: "#5ea1e6"
    finding: "#a58bdc"
    invariant: "#6cc08a"
    epic: "#d9c75a"
    task: "#8b929a"
    bug: "#e8915a"
    spike: "#5ec2c2"
    decision: "#d77bb0"
}
const BOX_W = 300
const MAIN_W = 420
const GAP = 150
const GAP_Y = 14
const TOP = 70
const LEFT = 20
const LINE = 15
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

# Split text into lines of at most n characters. Words are kept whole,
# except a word longer than a line, which is cut. Nothing is dropped.
def wrap [n: int] {
    $in | lines | each {|para|
        let words = ($para | split row " " | where $it != "" | each {|w|
            if ($w | str length) <= $n { [$w] } else {
                $w | split chars | chunks $n | each { str join }
            }
        } | flatten)
        if ($words | is-empty) { [""] } else {
            $words | reduce -f [] {|w, acc|
                if ($acc | is-empty) { [$w] } else {
                    let last = ($acc | last)
                    if (($last | str length) + 1 + ($w | str length)) <= $n {
                        $acc | drop 1 | append $"($last) ($w)"
                    } else { $acc | append $w }
                }
            }
        }
    } | flatten
}

# The lines of text in a box: the full title, and for the item that the
# graph is about, also its full description.
def box-lines [it, main: bool] {
    let chars = if $main { 62 } else { 44 }
    let title = ($it.title | wrap $chars)
    if not $main { return $title }
    let desc = ($it | get -o description | default "" | str trim)
    if $desc == "" { $title } else { $title | append "" | append ($desc | wrap $chars) }
}

def box-h [lines] { 26 + ($lines | length) * $LINE }

def box [it, x: int, y: int, w: int, lines] {
    let closed = $it.status == closed
    let fill = if $closed { "#222326" } else {
        $KIND_COLOR | get -o $it.issue_type | default "#2a2d32"
    }
    let stroke = if $closed { "#55595f" } else {
        $KIND_EDGE | get -o $it.issue_type | default "#8b929a"
    }
    let dash = if $closed { " stroke-dasharray='5 3'" } else { "" }
    let ink = if $closed { "#7d8288" } else { "#d4d7dc" }
    let head = ($"($it.id) · ($it.issue_type) · ($it.status)" | esc)
    let body = ($lines | enumerate | each {|e|
        $"<text x='($x + 10)' y='($y + 36 + $e.index * $LINE)' fill='($ink)'>($e.item | esc)</text>"
    })
    [
        "<g>"
        $"<rect x='($x)' y='($y)' width='($w)' height='(box-h $lines)' rx='6' fill='($fill)' stroke='($stroke)'($dash)/>"
        $"<text x='($x + 10)' y='($y + 18)' font-weight='bold' fill='($ink)'>($head)</text>"
    ] ++ $body ++ ["</g>"] | str join "\n"
}

# An arrow from the item that has the link to the item it points to.
# The label sits at the fraction `at` of the way, where the arrows part.
def edge [fx: int, fy: int, tx: int, ty: int, label: string, at: float] {
    let mx = (($fx + $tx) // 2)
    let lx = ($fx + ($tx - $fx) * $at | math round)
    let ly = ($fy + ($ty - $fy) * $at | math round)
    [
        $"<path d='M ($fx) ($fy) C ($mx) ($fy), ($mx) ($ty), ($tx) ($ty)' fill='none' stroke='#7d8590' marker-end='url\(#arrow\)'/>"
        $"<text x='($lx)' y='($ly - 5)' text-anchor='middle' font-size='11' fill='#c9d1d9' stroke='#17181b' stroke-width='3' paint-order='stroke'>($label | esc)</text>"
    ] | str join "\n"
}

# Stack the boxes of a column, centered in the height of the tallest
# column. Gives each id its y and its middle.
def stack [boxes, tallest: int] {
    let total = (column-h $boxes)
    let start = $TOP + (($tallest - $total) // 2)
    $boxes | reduce -f {y: $start, at: {}} {|b, acc|
        let h = (box-h $b.lines)
        {
            y: ($acc.y + $h + $GAP_Y)
            at: ($acc.at | insert $b.it.id {y: $acc.y, mid: ($acc.y + $h // 2)})
        }
    } | get at
}

def column-h [boxes] {
    if ($boxes | is-empty) { return 0 }
    ($boxes | each {|b| box-h $b.lines } | math sum) + (($boxes | length) - 1) * $GAP_Y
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
    let b0 = [{it: $me, lines: (box-lines $me true)}]
    let b1 = ($citers | each {|c| {it: $c, lines: (box-lines $c false)} })
    let b2 = ($col2 | each {|c| {it: $c, lines: (box-lines $c false)} })
    let tallest = ([(column-h $b0) (column-h $b1) (column-h $b2)] | math max)
    let p0 = (stack $b0 $tallest)
    let p1 = (stack $b1 $tallest)
    let p2 = (stack $b2 $tallest)
    let x0 = $LEFT
    let x1 = $x0 + $MAIN_W + $GAP
    let x2 = $x1 + $BOX_W + $GAP
    let right = if ($b2 | is-not-empty) { $x2 + $BOX_W } else if ($b1 | is-not-empty) {
        $x1 + $BOX_W
    } else { $x0 + $MAIN_W }
    let width = ([($right + $LEFT) 1000] | math max)
    let height = $TOP + $tallest + 20
    let m0 = ($p0 | get $id | get mid)
    let edges1 = ($citers | each {|c|
        edge $x1 ($p1 | get $c.id | get mid) ($x0 + $MAIN_W) $m0 $c.link 0.3
    })
    let edges2 = ($others | each {|o|
        edge ($x1 + $BOX_W) ($p1 | get $o.from | get mid) $x2 ($p2 | get $o.to | get mid) $o.type 0.8
    })
    let boxes = (($b0 | each {|b| box $b.it $x0 ($p0 | get $b.it.id | get y) $MAIN_W $b.lines })
        ++ ($b1 | each {|b| box $b.it $x1 ($p1 | get $b.it.id | get y) $BOX_W $b.lines })
        ++ ($b2 | each {|b| box $b.it $x2 ($p2 | get $b.it.id | get y) $BOX_W $b.lines }))
    let caption = ($"($me.id): ($me.title)" | clip 90 | esc)
    let open = ($citers | where status != closed | length)
    let n1 = ($citers | length)
    let count = if $n1 == 0 { "Nothing links to it." } else if $n1 == 1 {
        $"1 item links to it, ($open) of them open."
    } else { $"($n1) items link to it, ($open) of them open." }
    let sub = $"($count) Arrows point from an item to what it links to. Closed items are dashed.(if $wide { $' Over ($MAX_FAN) items, so what they link to is left out.' } else { '' })"
    [
        $"<svg xmlns='http://www.w3.org/2000/svg' width='($width)' height='($height)' viewBox='0 0 ($width) ($height)' font-family='Segoe UI, Helvetica, Arial, sans-serif' font-size='12'>"
        "<defs><marker id='arrow' viewBox='0 0 10 10' refX='10' refY='5' markerWidth='7' markerHeight='7' orient='auto'><path d='M 0 0 L 10 5 L 0 10 z' fill='#7d8590'/></marker></defs>"
        "<rect width='100%' height='100%' fill='#17181b'/>"
        $"<text x='($LEFT)' y='26' font-size='16' font-weight='bold' fill='#e6e8eb'>($caption)</text>"
        $"<text x='($LEFT)' y='46' fill='#9aa0a6'>($sub | esc)</text>"
    ] ++ $edges1 ++ $edges2 ++ $boxes ++ ["</svg>"]
    | str join "\n"
}

# Text for HTML: escaped, with `code` marked and item IDs linked to
# their place in the page. ids is a regex that matches the known IDs.
def inline [ids: string] {
    $in | esc
    | str replace --all --regex '`([^`]+)`' '<code>$1</code>'
    | str replace --all --regex $ids "<a href='#$1'>$1</a>"
}

def html-item [items, it, ids: string] {
    let acc = ($it | get -o acceptance_criteria | default "")
    let spec = ($it | get -o spec_id | default "")
    let cites = (cited-by $items $it.id)
    let color = ($KIND_EDGE | get -o $it.issue_type | default "#8b929a")
    [
        $"<section class='item' id='($it.id)' style='border-left-color: ($color)'>"
        $"<h3><a href='#($it.id)'>($it.id)</a>: ($it.title | inline $ids)</h3>"
        $"<div class='text'>($it | get -o description | default '' | inline $ids)</div>"
        (if $acc != "" { $"<p><b>Tests:</b> ($acc | inline $ids)</p>" })
        (if $spec != "" { $"<p><b>Background:</b> ($spec | inline $ids)</p>" })
        (if ($cites | is-not-empty) {
            $"<p><b>Cited by:</b> ($cites | str join ', ' | inline $ids)</p>"
        })
        "</section>"
    ] | compact | str join "\n"
}

# The whole spec as one HTML page, with nothing loaded from outside.
def html-page [items, name: string] {
    # Link only the IDs that have a place in the page. The longest come
    # first, so that v4 does not match inside v42.
    let kinds = ($SECTIONS | get kind)
    let shown = ($items | where {|it|
        let spec = ($it.status == pinned and $it.issue_type in $kinds)
        let risk = ($it.issue_type == decision
            and "risk" in ($it | get -o labels | default []))
        $spec or $risk
    })
    let alts = ($shown | get id | sort-by { str length } --reverse
        | each { str replace --all "." "\\." } | str join "|")
    let ids = $"\\b\(($alts)\)\\b"
    let sections = ($SECTIONS | each {|s|
        let rows = ($items | where issue_type == $s.kind | where status == pinned
            | sort-by --natural id)
        if ($rows | is-empty) { null } else {
            {heading: $s.heading, body: ($rows | each {|it| html-item $items $it $ids })}
        }
    } | compact)
    let risks = ($items
        | where issue_type == decision
        | where { "risk" in ($in | get -o labels | default []) }
        | sort-by --natural id
        | each {|it|
            let state = if $it.status == closed {
                $"settled: ($it | get -o close_reason | default '')"
            } else { "open" }
            $"<li><a href='#($it.id)' id='($it.id)'>($it.id)</a>: ($it.title | inline $ids) \(($state | inline $ids)\)</li>"
        })
    let toc = ($sections | each {|s| $"<a href='#($s.heading)'>($s.heading)</a>" }
        | append (if ($risks | is-empty) { [] } else { ["<a href='#Risks'>Risks</a>"] })
        | str join " · ")
    let date = (date now | format date '%Y-%m-%d')
    [
        "<!doctype html><html lang='en'><head><meta charset='utf-8'>"
        $"<title>Spec of ($name | esc)</title>"
        "<style>"
        "body { font: 15px/1.5 'Segoe UI', Helvetica, Arial, sans-serif; color: #d4d7dc; background: #17181b; max-width: 920px; margin: 0 auto; padding: 0 20px 60px; }"
        "nav { position: sticky; top: 0; background: #17181b; padding: 10px 0; border-bottom: 1px solid #33363b; }"
        "h1, h2, h3 { color: #e6e8eb; } h2 { margin-top: 36px; border-bottom: 1px solid #33363b; }"
        ".item { border-left: 6px solid #8b929a; padding: 2px 14px; margin: 14px 0; background: #212327; }"
        ".item h3 { font-size: 16px; margin: 8px 0; }"
        ".text { white-space: pre-wrap; }"
        "code { background: #2f3238; color: #e6c07b; padding: 0 3px; border-radius: 3px; font-size: 13px; }"
        "a { color: #6cb6ff; text-decoration: none; } a:hover { text-decoration: underline; }"
        ":target { outline: 2px solid #6cb6ff; } html { color-scheme: dark; background: #17181b; }"
        "</style></head><body>"
        $"<h1>Spec of ($name | esc)</h1>"
        $"<p>Made by speced-view from Beads on ($date). Do not edit or commit it.</p>"
        $"<nav>($toc)</nav>"
    ]
    | append ($sections | each {|s|
        [$"<h2 id='($s.heading)'>($s.heading)</h2>"] ++ $s.body
    } | flatten)
    | append (if ($risks | is-empty) { [] } else {
        ["<h2 id='Risks'>Risks</h2>" "<ul>"] ++ $risks ++ ["</ul>"]
    })
    | append "</body></html>"
    | str join "\n"
}

def temp-file [name: string] {
    let tmp = ($env.TEMP? | default ($env.TMPDIR? | default "/tmp"))
    $tmp | path join $name
}

# Without flags, print the spec as Markdown. --open saves it as HTML in
# the temp folder and opens it. --graph <id> prints an SVG of the item
# and what links to it; with --open, it saves and opens that instead.
def main [--graph: string, --open] {
    cd (^git rev-parse --show-toplevel | str trim)
    let items = (load-items)
    let name = (pwd | path basename)
    if $graph != null {
        let svg = (graph $items $graph)
        if $open {
            let file = (temp-file $"($graph).svg")
            $svg | save -f $file
            start $file
            print $file
        } else {
            $svg | print
        }
        return
    }
    if $open {
        let file = (temp-file $"spec-($name).html")
        html-page $items $name | save -f $file
        start $file
        print $file
        return
    }
    let parts = ($SECTIONS | each {|s| section $items $s.kind $s.heading }
        | flatten)
    [$"# Spec of ($name)" "" $"Made by speced-view from Beads on (date now | format date '%Y-%m-%d'). Do not edit or commit it." ""]
    | append $parts
    | append (risks $items)
    | str join "\n"
    | print
}
