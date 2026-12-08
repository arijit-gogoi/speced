//! Runs the real `spc` binary.

use std::process::{Command, Output};

use serde_json::Value;

fn spc(args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_spc"))
        .args(args)
        .output()
        .expect("spc starts")
}

/// `init` refuses to run here, which gives a failure to look at.
fn spc_outside_a_repo(args: &[&str]) -> Output {
    let temp = tempfile::TempDir::new().unwrap();
    // Git always looks in the current folder, so the ceiling has to be the one above it.
    let dir = temp.path().join("outside");
    std::fs::create_dir(&dir).unwrap();
    Command::new(env!("CARGO_BIN_EXE_spc"))
        .args(args)
        .current_dir(&dir)
        .env("GIT_CEILING_DIRECTORIES", temp.path())
        .output()
        .expect("spc starts")
}

fn stderr(output: &Output) -> String {
    String::from_utf8(output.stderr.clone()).expect("stderr is UTF-8")
}

fn json_error(output: &Output) -> Value {
    let value: Value = serde_json::from_slice(&output.stderr).expect("stderr is JSON");
    value["error"].clone()
}

#[test]
fn a_refused_command_says_how_to_fix_it_in_text() {
    let output = spc_outside_a_repo(&["init"]);
    assert_eq!(output.status.code(), Some(1));
    assert!(output.stdout.is_empty());
    let text = stderr(&output);
    assert!(text.starts_with("error: "), "{text}");
    assert!(text.contains("\nfix: "), "{text}");
}

#[test]
fn a_refused_command_says_how_to_fix_it_in_json() {
    let output = spc_outside_a_repo(&["init", "--json"]);
    assert_eq!(output.status.code(), Some(1));
    assert!(output.stdout.is_empty());
    let error = json_error(&output);
    assert_eq!(error["code"], "no_repo");
    assert!(!error["message"].as_str().unwrap().is_empty());
    assert!(!error["fix"].as_str().unwrap().is_empty());
}

#[test]
fn a_mistyped_command_suggests_the_right_one() {
    let output = spc(&["inot"]);
    assert_eq!(output.status.code(), Some(2));
    assert!(output.stdout.is_empty());
    let text = stderr(&output);
    assert!(text.contains("Did you mean `init`?"), "{text}");
}

#[test]
fn a_mistyped_command_is_json_when_asked() {
    for args in [["--json", "inot"], ["inot", "--json"]] {
        let output = spc(&args);
        assert_eq!(output.status.code(), Some(2));
        assert_eq!(json_error(&output)["code"], "unknown_command");
    }
}

#[test]
fn a_call_with_no_command_is_an_error() {
    let output = spc(&["--json"]);
    assert_eq!(output.status.code(), Some(2));
    assert_eq!(json_error(&output)["code"], "missing_command");
}

#[test]
fn an_unknown_option_is_an_error() {
    let output = spc(&["init", "--json", "--wrong"]);
    assert_eq!(output.status.code(), Some(2));
    assert_eq!(json_error(&output)["code"], "unknown_argument");
}

#[test]
fn json_after_a_double_dash_is_not_the_option() {
    let output = spc(&["init", "--", "--json"]);
    assert_eq!(output.status.code(), Some(2));
    assert!(stderr(&output).starts_with("error: "));
}

#[test]
fn help_goes_to_stdout() {
    let output = spc(&["--help"]);
    assert_eq!(output.status.code(), Some(0));
    assert!(output.stderr.is_empty());
    assert!(String::from_utf8(output.stdout).unwrap().contains("init"));
}
