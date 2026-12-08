//! Runs `spc init` in real git repos.

use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

use serde_json::Value;
use speced::repo::Repo;
use tempfile::TempDir;

fn git(dir: &Path, args: &[&str]) -> String {
    let output = Command::new("git")
        .args(["-c", "user.name=test", "-c", "user.email=test@example.com"])
        .args(args)
        .current_dir(dir)
        .output()
        .expect("git starts");
    assert!(
        output.status.success(),
        "git {args:?}: {}",
        String::from_utf8_lossy(&output.stderr)
    );
    String::from_utf8(output.stdout).unwrap()
}

/// A repo with one commit, in a folder named `main`.
fn new_repo(temp: &TempDir) -> PathBuf {
    let main = temp.path().join("main");
    fs::create_dir(&main).unwrap();
    git(&main, &["init", "-q", "-b", "main"]);
    git(&main, &["commit", "-q", "--allow-empty", "-m", "first"]);
    main
}

fn init(dir: &Path) -> Value {
    let output = Command::new(env!("CARGO_BIN_EXE_spc"))
        .args(["init", "--json"])
        .current_dir(dir)
        .output()
        .unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    serde_json::from_slice(&output.stdout).unwrap()
}

fn add_goal(dir: &Path) {
    let db = Repo::find(dir).unwrap().open_database().unwrap();
    db.execute(
        "INSERT INTO item (id, kind, number, name, text) VALUES ('aaaaaaaa', 'goal', 1, 'goal', 'x')",
        [],
    )
    .unwrap();
}

fn count_items(dir: &Path) -> i64 {
    let db = Repo::find(dir).unwrap().open_database().unwrap();
    db.query_row("SELECT count(*) FROM item", [], |row| row.get(0))
        .unwrap()
}

#[test]
fn git_tracks_the_config_but_not_the_database() {
    let temp = TempDir::new().unwrap();
    let main = new_repo(&temp);
    init(&main);
    assert!(main.join(".speced/spec.db").is_file());
    assert_eq!(
        git(&main, &["status", "--porcelain", "-uall"]),
        "?? .speced/.gitattributes\n?? .speced/config.toml\n"
    );
    let eol = git(&main, &["check-attr", "eol", ".speced/export.jsonl"]);
    assert_eq!(eol, ".speced/export.jsonl: eol: lf\n");
}

#[test]
fn a_rust_project_gets_the_cargo_runner() {
    let temp = TempDir::new().unwrap();
    let main = new_repo(&temp);
    fs::write(main.join("Cargo.toml"), "").unwrap();
    init(&main);
    let config: toml::Table = fs::read_to_string(main.join(".speced/config.toml"))
        .unwrap()
        .parse()
        .unwrap();
    let cargo = &config["runner"]["cargo"];
    assert_eq!(cargo["test"][2].as_str(), Some("{test}"));
    assert_eq!(
        cargo["passed"].as_str(),
        Some(r"^test {test}( - should panic)? \.\.\. ok$")
    );
    assert_eq!(cargo["all"][1].as_str(), Some("test"));
}

#[test]
fn another_project_gets_no_runner() {
    let temp = TempDir::new().unwrap();
    let main = new_repo(&temp);
    init(&main);
    let config: toml::Table = fs::read_to_string(main.join(".speced/config.toml"))
        .unwrap()
        .parse()
        .unwrap();
    assert!(config.is_empty());
}

#[test]
fn running_init_again_changes_nothing() {
    let temp = TempDir::new().unwrap();
    let main = new_repo(&temp);
    init(&main);
    add_goal(&main);
    fs::write(main.join(".speced/config.toml"), "gate = \"hard\"\n").unwrap();
    let exclude = fs::read_to_string(main.join(".git/info/exclude")).unwrap();

    assert_eq!(init(&main)["created"], Value::Array(vec![]));
    assert_eq!(count_items(&main), 1);
    assert_eq!(
        fs::read_to_string(main.join(".speced/config.toml")).unwrap(),
        "gate = \"hard\"\n"
    );
    assert_eq!(
        fs::read_to_string(main.join(".git/info/exclude")).unwrap(),
        exclude
    );
}

#[test]
fn two_worktrees_open_the_same_database() {
    let temp = TempDir::new().unwrap();
    let main = new_repo(&temp);
    let other = temp.path().join("other");
    git(&main, &["worktree", "add", "-q", "../other"]);

    // Starting from the linked worktree is the harder case.
    let from_other = init(&other);
    let from_main = init(&main);
    assert_eq!(from_other["database"], from_main["database"]);
    assert!(main.join(".speced/spec.db").is_file());
    assert!(!other.join(".speced/spec.db").exists());
    assert!(other.join(".speced/config.toml").is_file());

    add_goal(&other);
    assert_eq!(count_items(&main), 1);
    assert!(!git(&main, &["status", "--porcelain", "-uall"]).contains("spec.db"));
}

#[test]
fn a_subfolder_uses_the_database_of_its_repo() {
    let temp = TempDir::new().unwrap();
    let main = new_repo(&temp);
    let sub = main.join("a/b");
    fs::create_dir_all(&sub).unwrap();
    init(&sub);
    assert!(main.join(".speced/spec.db").is_file());
    assert!(!sub.join(".speced").exists());
}

#[test]
fn worktrees_of_a_bare_repo_share_a_database_inside_it() {
    // A bare repo is often named `.git`, which looks like a normal checkout.
    for name in ["project.git", ".git"] {
        let temp = TempDir::new().unwrap();
        new_repo(&temp);
        let bare = temp.path().join(name);
        git(temp.path(), &["clone", "-q", "--bare", "main", name]);
        git(&bare, &["worktree", "add", "-q", "../one", "main"]);
        git(&bare, &["worktree", "add", "-q", "-b", "two", "../two"]);

        let one = temp.path().join("one");
        let two = temp.path().join("two");
        init(&one);
        add_goal(&one);
        assert_eq!(count_items(&two), 1);
        assert!(bare.join(".speced/spec.db").is_file());
    }
}

#[test]
fn a_command_before_init_says_to_run_init() {
    let temp = TempDir::new().unwrap();
    let main = new_repo(&temp);
    let error = Repo::find(&main).unwrap().open_database().unwrap_err();
    assert_eq!(error.code(), "not_initialized");
    assert!(error.to_text().contains("spc init"));
    assert!(!main.join(".speced").exists());
}
