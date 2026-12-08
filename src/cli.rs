use clap::{Parser, Subcommand};

use crate::{Error, Output};

/// Keeps a project's spec and prints the slice an agent needs for a task.
#[derive(Parser)]
#[command(name = "spc", version, arg_required_else_help = false)]
pub struct Cli {
    /// Print results and errors as JSON
    #[arg(long, global = true)]
    pub json: bool,

    #[command(subcommand)]
    pub command: Command,
}

#[derive(Subcommand)]
pub enum Command {
    /// Create .speced/ in the repo
    Init,
}

pub fn dispatch(command: Command) -> Result<Output, Error> {
    match command {
        Command::Init => Err(Error::failure(
            "not_built",
            "`spc init` is not built yet.",
            "Build it first: run `bd show speced-bmc.4` to see the task.",
        )),
    }
}
