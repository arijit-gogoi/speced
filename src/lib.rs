//! `spc` keeps a project's spec in SQLite. `SPEC.md` holds the rules it follows.

mod change;
mod cli;
pub mod db;
mod error;
mod history;
mod init;
mod item;
mod lookup;
mod name;
mod output;
pub mod repo;
mod text;

pub use error::Error;
pub use output::{Outcome, Output};

use std::ffi::OsString;

use clap::Parser;

/// Runs one `spc` call. The first argument is the program name.
pub fn run(args: impl IntoIterator<Item = OsString>) -> Outcome {
    let args: Vec<OsString> = args.into_iter().collect();
    match cli::Cli::try_parse_from(&args) {
        Ok(cli) => Outcome::new(cli::dispatch(cli.command), cli.json),
        Err(err) if err.exit_code() == 0 => Outcome::help(err.to_string()),
        // The arguments did not parse, so `--json` has to be looked up by hand.
        Err(err) => Outcome::new(Err(Error::from_clap(&err)), wants_json(&args)),
    }
}

fn wants_json(args: &[OsString]) -> bool {
    args.iter()
        .take_while(|arg| *arg != "--")
        .any(|arg| arg == "--json")
}
