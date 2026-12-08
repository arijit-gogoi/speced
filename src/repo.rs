//! Finds the folders `spc` uses in a git repo.

use std::path::{Path, PathBuf};
use std::process::Command;

use rusqlite::Connection;

use crate::{Error, db};

const FOLDER: &str = ".speced";
const DATABASE: &str = "spec.db";

/// Where one worktree keeps its files, and where its clone keeps the database.
#[derive(Debug)]
pub struct Repo {
    worktree: PathBuf,
    /// The git folder that all worktrees of the clone share.
    git_dir: PathBuf,
    /// The folder that holds the shared `.speced/`.
    shared: PathBuf,
}

impl Repo {
    /// Finds the repo that `dir` is in.
    pub fn find(dir: &Path) -> Result<Self, Error> {
        let git_dir = git_path(dir, "--git-common-dir").map_err(|reason| {
            Error::failure(
                "no_repo",
                format!(
                    "{} is not in a git repo that spc can use: {reason}",
                    dir.display()
                ),
                "Go to a git repo, or run `git init` to make one.",
            )
        })?;
        let worktree = git_path(dir, "--show-toplevel").map_err(|reason| {
            Error::failure(
                "no_worktree",
                format!("{} is not in a worktree: {reason}", dir.display()),
                "Go to a worktree of this repo. `git worktree list` shows them.",
            )
        })?;
        let shared = shared_folder(&git_dir)?;
        Ok(Self {
            worktree,
            git_dir,
            shared,
        })
    }

    /// The database that all worktrees of the clone share.
    pub fn database(&self) -> PathBuf {
        self.shared.join(FOLDER).join(DATABASE)
    }

    pub fn open_database(&self) -> Result<Connection, Error> {
        db::open(&self.database())
    }

    pub(crate) fn worktree(&self) -> &Path {
        &self.worktree
    }

    /// The `.speced/` folder of this worktree, for the files that git tracks.
    pub(crate) fn tracked_folder(&self) -> PathBuf {
        self.worktree.join(FOLDER)
    }

    /// Git's own ignore file for this clone. It covers every worktree.
    pub(crate) fn exclude_file(&self) -> PathBuf {
        self.git_dir.join("info").join("exclude")
    }
}

/// Every worktree has to get the same answer, so this depends on nothing but the shared git folder.
fn shared_folder(git_dir: &Path) -> Result<PathBuf, Error> {
    let mut command = Command::new("git");
    command.arg("--git-dir").arg(git_dir);
    command.args(["rev-parse", "--is-bare-repository"]);
    command.env_remove("GIT_DIR").env_remove("GIT_WORK_TREE");
    let bare = git(command).map_err(|reason| {
        Error::failure(
            "git_failed",
            format!("Git cannot read {}: {reason}", git_dir.display()),
            "Run `git status` and fix what it reports.",
        )
    })?;
    Ok(match git_dir.parent() {
        Some(checkout) if bare == "false" && git_dir.ends_with(".git") => checkout.to_path_buf(),
        // A bare repo has no main checkout. The git folder of a submodule does not lead to one.
        _ => git_dir.to_path_buf(),
    })
}

fn git_path(dir: &Path, what: &str) -> Result<PathBuf, String> {
    let mut command = Command::new("git");
    command.arg("-C").arg(dir);
    command.args(["rev-parse", "--path-format=absolute", what]);
    // Git prints `/` on Windows too. Collecting the parts gives the usual separators.
    git(command).map(|path| Path::new(&path).components().collect())
}

fn git(mut command: Command) -> Result<String, String> {
    let output = command
        .output()
        .map_err(|err| format!("git did not start ({err})"))?;
    if !output.status.success() {
        return Err(String::from_utf8_lossy(&output.stderr).trim().to_string());
    }
    let text = String::from_utf8(output.stdout).map_err(|err| err.to_string())?;
    Ok(text.trim_end_matches(['\r', '\n']).to_string())
}
