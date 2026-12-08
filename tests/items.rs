//! Adds, changes and finds items with the real `spc` binary.

use std::io::Write;
use std::process::{Command, Output, Stdio};

use rusqlite::Connection;
use rusqlite::types::Value as SqlValue;
use serde_json::Value;
use speced::repo::Repo;
use tempfile::TempDir;

struct Project {
    dir: TempDir,
}

impl Project {
    fn new() -> Self {
        let dir = TempDir::new().unwrap();
        let mut git = Command::new("git");
        git.args(["init", "-q"]).current_dir(dir.path());
        assert!(git.status().unwrap().success());
        let project = Self { dir };
        project.ok(&["init"]);
        project
    }

    fn command(&self, args: &[&str]) -> Command {
        let mut command = Command::new(env!("CARGO_BIN_EXE_spc"));
        command.args(args).current_dir(self.dir.path());
        command
    }

    fn json(&self, args: &[&str]) -> Output {
        self.command(&["--json"]).args(args).output().unwrap()
    }

    /// Runs a call that has to work.
    fn ok(&self, args: &[&str]) -> Value {
        success(&self.json(args))
    }

    fn text(&self, args: &[&str]) -> String {
        let output = self.command(args).output().unwrap();
        assert!(output.status.success(), "{args:?}");
        String::from_utf8(output.stdout).unwrap()
    }

    fn pipe(&self, args: &[&str], input: &[u8]) -> Output {
        let mut child = self
            .command(&["--json"])
            .args(args)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .unwrap();
        child.stdin.take().unwrap().write_all(input).unwrap();
        child.wait_with_output().unwrap()
    }

    /// Runs a call that has to be refused, and checks that it wrote nothing (V5).
    fn refused(&self, args: &[&str], code: &str) -> Value {
        let before = self.dump();
        let output = self.json(args);
        let error = failure(&output);
        assert_eq!(error["code"], code, "{args:?}: {error}");
        assert_eq!(output.status.code(), Some(1), "{args:?}");
        assert!(!string(&error["fix"]).is_empty(), "{args:?}");
        assert_eq!(self.dump(), before, "{args:?} changed the database");
        error
    }

    fn db(&self) -> Connection {
        Repo::find(self.dir.path())
            .unwrap()
            .open_database()
            .unwrap()
    }

    /// Every row of every table.
    fn dump(&self) -> Vec<String> {
        let db = self.db();
        let tables: Vec<String> = db
            .prepare("SELECT name FROM sqlite_schema WHERE type = 'table' ORDER BY name")
            .unwrap()
            .query_map([], |row| row.get(0))
            .unwrap()
            .collect::<Result<_, _>>()
            .unwrap();
        let mut dump = Vec::new();
        for table in tables {
            let mut query = db.prepare(&format!("SELECT * FROM {table}")).unwrap();
            let columns = query.column_count();
            let mut rows = query.query([]).unwrap();
            while let Some(row) = rows.next().unwrap() {
                let values: Vec<SqlValue> = (0..columns).map(|i| row.get(i).unwrap()).collect();
                dump.push(format!("{table} {values:?}"));
            }
        }
        dump
    }

    fn label_of(&self, wanted: &str) -> String {
        string(&self.ok(&["history", wanted])["item"]["label"])
    }
}

fn success(output: &Output) -> Value {
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    serde_json::from_slice(&output.stdout).unwrap()
}

fn failure(output: &Output) -> Value {
    assert!(!output.status.success());
    assert!(output.stdout.is_empty());
    let value: Value = serde_json::from_slice(&output.stderr).unwrap();
    value["error"].clone()
}

fn string(value: &Value) -> String {
    value.as_str().unwrap().to_string()
}

#[test]
fn add_makes_a_label_from_the_kind_the_number_and_the_text() {
    let project = Project::new();
    let task = &project.ok(&["add", "task", "Parse the config file"])["item"];
    assert_eq!(task["label"], "T1-parse-the-config-file");
    assert_eq!(task["status"], "open");
    let named = &project.ok(&["add", "task", "Write it", "--name", "writer"])["item"];
    assert_eq!(named["label"], "T2-writer");
    for (kind, label) in [
        ("goal", "G1-x"),
        ("constraint", "C1-x"),
        ("interface", "I1-x"),
        ("research", "R1-x"),
        ("invariant", "V1-x"),
        ("epic", "E1-x"),
        ("bug", "B1-x"),
    ] {
        assert_eq!(project.ok(&["add", kind, "x"])["item"]["label"], label);
        assert_eq!(project.label_of(&label[..2]), label);
    }
}

#[test]
fn every_id_form_finds_the_item() {
    let project = Project::new();
    let item = project.ok(&["add", "task", "x", "--name", "token-expiry"])["item"].clone();
    project.ok(&["add", "task", "y", "--name", "other"]);
    let id = string(&item["id"]);
    let history = project.text(&["history", "T1"]);
    let short = history
        .lines()
        .next()
        .and_then(|line| line.strip_prefix("T1-token-expiry ("))
        .and_then(|line| line.strip_suffix(')'))
        .unwrap();
    assert!(id.starts_with(short));
    for wanted in [&id, short, "T1", "token-expiry", "T1-token-expiry"] {
        assert_eq!(project.label_of(wanted), "T1-token-expiry", "{wanted}");
    }
    let too_big = "T99999999999999999999";
    for wanted in ["", "T", "T9", "t1", too_big, "nothing", "%", "é"] {
        project.refused(&["history", wanted], "unknown_item");
    }
}

#[test]
fn v3_ids_numbers_and_names_are_never_reused() {
    let project = Project::new();
    let first = project.ok(&["add", "task", "x", "--name", "parser"])["item"].clone();
    project.ok(&["rename", "T1", "reader"]);
    project.ok(&["edit", "T1", "y"]);
    assert_eq!(project.ok(&["history", "T1"])["item"]["id"], first["id"]);
    for name in ["parser", "reader"] {
        project.refused(&["add", "task", "z", "--name", name], "name_taken");
    }
    project.ok(&["remove", "T1"]);
    for name in ["parser", "reader"] {
        project.refused(&["add", "task", "z", "--name", name], "name_taken");
    }
    let second = project.ok(&["add", "task", "z"])["item"].clone();
    assert_eq!(second["label"], "T2-z");
    assert_ne!(second["id"], first["id"]);
    project.refused(&["rename", "T2", "parser"], "name_taken");
    // Another kind has its own names.
    project.ok(&["add", "bug", "z", "--name", "parser"]);
}

#[test]
fn v5_a_refused_write_changes_nothing_and_says_how_to_fix_it() {
    let project = Project::new();
    project.ok(&["add", "task", "Parse the config file"]);
    project.ok(&["add", "invariant", "It holds", "--name", "holds"]);
    project.ok(&["add", "task", "Old", "--name", "old"]);
    project.ok(&["remove", "old"]);

    let error = project.refused(&["add", "task", "Parse the config, file!"], "name_taken");
    assert!(string(&error["fix"]).contains("--name"));
    project.refused(&["add", "task", "日本"], "no_name");
    project.refused(&["add", "task", "x", "--name", "Bad Name"], "bad_name");
    project.refused(&["add", "task", "  "], "empty_text");
    project.refused(&["edit", "T1", ""], "empty_text");
    project.refused(&["edit", "T9", "x"], "unknown_item");
    project.refused(&["rename", "T1", "Bad_Name"], "bad_name");
    project.refused(&["note", "T1", ""], "empty_text");
    project.refused(&["note", "holds", "x"], "no_notes");
    project.refused(&["edit", "old", "x"], "item_removed");
    project.refused(&["rename", "old", "x"], "item_removed");
    project.refused(&["note", "old", "x"], "item_removed");
    project.refused(&["remove", "old"], "item_removed");
}

#[test]
fn v7_history_keeps_every_version_after_edits_and_removal() {
    let project = Project::new();
    project.ok(&["add", "task", "first text", "--name", "parser"]);
    assert_eq!(project.ok(&["edit", "T1", "second text"])["changed"], true);
    assert_eq!(project.ok(&["edit", "T1", "second text"])["changed"], false);
    project.ok(&["rename", "T1", "reader"]);
    project.ok(&["remove", "T1"]);

    let history = project.ok(&["history", "T1"]);
    assert_eq!(history["item"]["removed"], true);
    let versions: Vec<String> = history["versions"]
        .as_array()
        .unwrap()
        .iter()
        .map(|v| format!("{} {} {}", v["name"], v["text"], v["removed"]))
        .collect();
    assert_eq!(
        versions,
        [
            r#""parser" "first text" false"#,
            r#""parser" "second text" false"#,
            r#""reader" "second text" false"#,
            r#""reader" "second text" true"#,
        ]
    );
    let text = project.text(&["history", "T1"]);
    for part in [
        "added as parser: first text\n",
        "text: second text\n",
        "renamed: parser to reader\n",
        "  removed\n",
    ] {
        assert!(text.contains(part), "{part} is not in {text}");
    }
}

#[test]
fn removing_an_item_removes_its_links_and_keeps_them_in_history() {
    let project = Project::new();
    let add = |kind: &str, text: &str| string(&project.ok(&["add", kind, text])["item"]["id"]);
    let task = add("task", "x");
    let other = add("task", "y");
    let invariant = add("invariant", "z");
    let db = project.db();
    for (from, link_type, to) in [
        (&task, "cites", &invariant),
        (&other, "cites", &invariant),
        (&other, "blocks", &task),
    ] {
        db.execute(
            "INSERT INTO link (from_id, type, to_id) VALUES (?1, ?2, ?3)",
            (from, link_type, to),
        )
        .unwrap();
    }
    db.execute(
        "INSERT INTO test (invariant_id, runner, name) VALUES (?1, 'cargo', 'it_works')",
        [&invariant],
    )
    .unwrap();
    db.execute(
        "INSERT INTO claim (task_id, claimed_by) VALUES (?1, 'agent')",
        [&task],
    )
    .unwrap();
    let count = |sql: &str| db.query_row(sql, [], |row| row.get::<_, i64>(0)).unwrap();

    assert_eq!(project.ok(&["history", "T1"])["item"]["status"], "claimed");
    assert_eq!(project.ok(&["remove", "T1"])["links_removed"], 2);
    assert_eq!(
        count("SELECT count(*) FROM link WHERE removed_at IS NULL"),
        1
    );
    assert_eq!(count("SELECT count(*) FROM claim"), 0);
    let text = project.text(&["history", "T1"]);
    assert!(text.contains("unlinked: T2-y blocks T1-x"), "{text}");

    assert_eq!(project.ok(&["remove", "V1"])["links_removed"], 2);
    let text = project.text(&["history", "V1"]);
    assert!(
        text.contains("unlinked: V1-z proven by cargo:it_works"),
        "{text}"
    );
}

#[test]
fn v9_a_label_whose_number_and_name_disagree_is_refused() {
    let project = Project::new();
    project.ok(&["add", "task", "x", "--name", "parser"]);
    project.ok(&["add", "task", "y", "--name", "writer"]);
    for (wanted, right) in [
        ("T1-writer", "T2-writer"),
        ("T1-typo", "T1-parser"),
        ("T1-", "T1-parser"),
        ("T9-writer", "T2-writer"),
    ] {
        for args in [
            &["history", wanted][..],
            &["edit", wanted, "z"],
            &["remove", wanted],
        ] {
            let fix = string(&project.refused(args, "label_mismatch")["fix"]);
            let suggestion = format!("Did you mean `{right}`?");
            assert!(fix.starts_with(&suggestion), "{wanted}: {fix}");
        }
    }
}

#[test]
fn v10_a_renamed_item_is_found_by_its_old_name() {
    let project = Project::new();
    project.ok(&["add", "task", "x", "--name", "parser"]);
    project.ok(&["rename", "parser", "reader"]);
    project.ok(&["rename", "reader", "loader"]);
    for wanted in ["parser", "T1-parser", "reader", "T1-reader", "loader"] {
        assert_eq!(project.label_of(wanted), "T1-loader", "{wanted}");
    }
    project.ok(&["rename", "T1", "parser"]);
    assert_eq!(project.label_of("loader"), "T1-parser");
}

#[test]
fn v29_a_name_or_id_that_matches_several_items_is_refused() {
    let project = Project::new();
    let db = project.db();
    for (id, kind, number, name) in [
        ("mmmmmmmm", "invariant", 1, "parser"),
        ("nnnnnnnn", "constraint", 1, "parser"),
        ("abcdefgh", "goal", 1, "one"),
        ("abcxefgh", "goal", 2, "abcd"),
    ] {
        db.execute(
            "INSERT INTO item (id, kind, number, name, text) VALUES (?1, ?2, ?3, ?4, 'x')",
            (id, kind, number, name),
        )
        .unwrap();
    }
    for (wanted, labels) in [
        ("parser", ["V1-parser", "C1-parser"]),
        ("abc", ["G1-one", "G2-abcd"]),
        // The start of one ID and the name of another item.
        ("abcd", ["G1-one", "G2-abcd"]),
    ] {
        for args in [&["history", wanted][..], &["edit", wanted, "z"]] {
            let message = string(&project.refused(args, "ambiguous_item")["message"]);
            for label in labels {
                assert!(message.contains(label), "{message}");
            }
        }
    }
}

#[test]
fn v31_notes_added_at_the_same_time_are_all_kept() {
    let project = Project::new();
    project.ok(&["add", "task", "the text"]);
    project.ok(&["note", "T1", "the first note"]);
    let children: Vec<_> = (0..8)
        .map(|number| {
            project
                .command(&["note", "T1", &format!("note {number}")])
                .stdout(Stdio::null())
                .spawn()
                .unwrap()
        })
        .collect();
    for mut child in children {
        assert!(child.wait().unwrap().success());
    }
    let history = project.ok(&["history", "T1"]);
    assert_eq!(history["item"]["text"], "the text");
    assert_eq!(history["versions"].as_array().unwrap().len(), 1);
    let notes = history["notes"].as_array().unwrap();
    let mut notes: Vec<String> = notes.iter().map(|note| string(&note["text"])).collect();
    assert_eq!(notes.remove(0), "the first note");
    notes.sort();
    let expected: Vec<String> = (0..8).map(|number| format!("note {number}")).collect();
    assert_eq!(notes, expected);
}

#[test]
fn a_done_task_still_takes_notes() {
    let project = Project::new();
    project.ok(&["add", "task", "x"]);
    project
        .db()
        .execute("UPDATE item SET status = 'done'", [])
        .unwrap();
    project.ok(&["note", "T1", "seen again"]);
}

#[test]
fn a_dash_reads_the_text_from_stdin() {
    let project = Project::new();
    let text = "Run `spc \"x\"` $HOME\r\nand 'y'\r\n";
    let added = success(&project.pipe(&["add", "task", "-", "--name", "a"], text.as_bytes()));
    assert_eq!(added["item"]["text"], "Run `spc \"x\"` $HOME\nand 'y'");
    let edited = success(&project.pipe(&["edit", "T1", "-"], "\u{feff}é\n".as_bytes()));
    assert_eq!(edited["item"]["text"], "é");
    let noted = success(&project.pipe(&["note", "T1", "-"], b"seen\n"));
    assert_eq!(noted["note"]["text"], "seen");

    let before = project.dump();
    for (input, code) in [(&b"\n"[..], "empty_text"), (b"\xff\xfe", "not_utf8")] {
        let error = failure(&project.pipe(&["edit", "T1", "-"], input));
        assert_eq!(error["code"], code);
    }
    assert_eq!(project.dump(), before);
}

#[test]
fn a_text_can_start_with_a_hyphen() {
    let project = Project::new();
    let item = &project.ok(&["add", "task", "--exact needs a path", "--name", "exact"])["item"];
    assert_eq!(item["text"], "--exact needs a path");
    assert_eq!(item["name"], "exact");
    project.ok(&["note", "T1", "- a list item"]);

    // The options still work after such a text.
    let output = project
        .command(&["note", "T1", "-v is short", "--json"])
        .output()
        .unwrap();
    assert_eq!(success(&output)["note"]["text"], "-v is short");
}

#[test]
fn a_mistyped_kind_suggests_the_right_one() {
    let project = Project::new();
    let output = project.json(&["add", "tsk", "x"]);
    assert_eq!(output.status.code(), Some(2));
    let error = failure(&output);
    assert!(string(&error["fix"]).contains("`task`"), "{error}");
    assert!(string(&error["message"]).contains("invariant"), "{error}");
}
