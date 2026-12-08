use std::path::PathBuf;

use clap::{Parser, Subcommand};

use crate::item::Kind;
use crate::{Error, Output, change, history, init, text};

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
    /// Add an item
    Add {
        kind: Kind,
        /// The text of the item, or `-` to read it from stdin
        #[arg(allow_hyphen_values = true)]
        text: String,
        /// The short name. Without it, the first words of the text make the name
        #[arg(long)]
        name: Option<String>,
    },
    /// Change the text of an item and keep the old version
    Edit {
        /// An ID, a number such as T12, a name or a label
        item: String,
        /// The new text, or `-` to read it from stdin
        #[arg(allow_hyphen_values = true)]
        text: String,
    },
    /// Add a dated note to a task, an epic or a bug
    Note {
        /// An ID, a number such as T12, a name or a label
        item: String,
        /// The text of the note, or `-` to read it from stdin
        #[arg(allow_hyphen_values = true)]
        text: String,
    },
    /// Change the short name of an item. The old name still finds it
    Rename {
        /// An ID, a number such as T12, a name or a label
        item: String,
        name: String,
    },
    /// Remove an item and its links, and keep both in history
    Remove {
        /// An ID, a number such as T12, a name or a label
        item: String,
    },
    /// Show how an item changed
    History {
        /// An ID, a number such as T12, a name or a label
        item: String,
    },
}

pub fn dispatch(command: Command) -> Result<Output, Error> {
    let dir = current_dir()?;
    match command {
        Command::Init => init::run(&dir),
        Command::Add { kind, text, name } => {
            change::add(&dir, kind, &text::read(text)?, name.as_deref())
        }
        Command::Edit { item, text } => change::edit(&dir, &item, &text::read(text)?),
        Command::Note { item, text } => change::note(&dir, &item, &text::read(text)?),
        Command::Rename { item, name } => change::rename(&dir, &item, &name),
        Command::Remove { item } => change::remove(&dir, &item),
        Command::History { item } => history::run(&dir, &item),
    }
}

fn current_dir() -> Result<PathBuf, Error> {
    std::env::current_dir().map_err(|err| {
        Error::failure(
            "no_folder",
            format!("The current folder cannot be used: {err}"),
            "Go to a folder that exists and try again.",
        )
    })
}
