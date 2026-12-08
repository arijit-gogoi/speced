//! `spc init`

use std::fs;
use std::io::{ErrorKind, Write};
use std::path::{Path, PathBuf};

use serde_json::json;

use crate::repo::Repo;
use crate::{Error, Output, db};

const IGNORE_DATABASE: &str = "/.speced/spec.db*";
const ATTRIBUTES: &str = "export.jsonl text eol=lf\n";
const CONFIG: &str = "# Settings for spc. Git tracks this file.\n";
const CARGO_RUNNER: &str = r#"
[runner.cargo]
test = ["cargo", "test", "{test}", "--", "--exact"]
passed = '^test {test}( - should panic)? \.\.\. ok$'
all = ["cargo", "test"]
"#;

/// Creates what is missing and leaves everything else alone, so it is safe to run again.
pub fn run(dir: &Path) -> Result<Output, Error> {
    let repo = Repo::find(dir)?;
    let mut created: Vec<PathBuf> = Vec::new();

    let database = repo.database();
    ignore_database(&repo.exclude_file())?;
    create_folder(database.parent().expect("the database is in a folder"))?;
    let is_new = !database.exists();
    db::create(&database)?;
    if is_new {
        created.push(database.clone());
    }

    let folder = repo.tracked_folder();
    create_folder(&folder)?;
    let mut config = CONFIG.to_string();
    if repo.worktree().join("Cargo.toml").is_file() {
        config.push_str(CARGO_RUNNER);
    }
    for (name, content) in [
        ("config.toml", config.as_str()),
        (".gitattributes", ATTRIBUTES),
    ] {
        let path = folder.join(name);
        if create_file(&path, content)? {
            created.push(path);
        }
    }

    let mut text: String = created
        .iter()
        .map(|path| format!("Created {}\n", path.display()))
        .collect();
    if created.is_empty() {
        text = format!("Already set up. The database is {}\n", database.display());
    }
    Ok(Output {
        text,
        json: json!({"database": database, "created": created}),
    })
}

/// Every database is made by `spc init`, so this reaches every clone without a tracked file.
fn ignore_database(exclude: &Path) -> Result<(), Error> {
    let old = match fs::read_to_string(exclude) {
        Ok(text) => text,
        Err(err) if err.kind() == ErrorKind::NotFound => String::new(),
        Err(err) => return Err(Error::file("read", exclude, &err)),
    };
    if old.lines().any(|line| line == IGNORE_DATABASE) {
        return Ok(());
    }
    create_folder(exclude.parent().expect("the exclude file is in a folder"))?;
    let gap = if old.is_empty() || old.ends_with('\n') {
        ""
    } else {
        "\n"
    };
    fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(exclude)
        .and_then(|mut file| writeln!(file, "{gap}{IGNORE_DATABASE}"))
        .map_err(|err| Error::file("write", exclude, &err))
}

fn create_folder(path: &Path) -> Result<(), Error> {
    fs::create_dir_all(path).map_err(|err| Error::file("create", path, &err))
}

/// Returns false if the file was already there.
fn create_file(path: &Path, content: &str) -> Result<bool, Error> {
    let file = fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(path);
    match file.and_then(|mut file| file.write_all(content.as_bytes())) {
        Ok(()) => Ok(true),
        Err(err) if err.kind() == ErrorKind::AlreadyExists => Ok(false),
        Err(err) => Err(Error::file("create", path, &err)),
    }
}
