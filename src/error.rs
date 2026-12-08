use clap::error::{ContextKind, ContextValue, ErrorKind};
use serde_json::{Value, json};

/// Why a call did not work. Every error says how to fix the call (V5).
#[derive(Debug)]
pub struct Error {
    code: &'static str,
    message: String,
    fix: String,
    exit_code: u8,
}

impl Error {
    /// `spc` understood the call but refused it or could not do it.
    ///
    /// Scripts rely on `code`, so it keeps its meaning between versions.
    pub fn failure(code: &'static str, message: impl Into<String>, fix: impl Into<String>) -> Self {
        Self {
            code,
            message: message.into(),
            fix: fix.into(),
            exit_code: 1,
        }
    }

    /// The command was typed wrong.
    pub(crate) fn from_clap(err: &clap::Error) -> Self {
        let code = match err.kind() {
            ErrorKind::InvalidSubcommand => "unknown_command",
            ErrorKind::MissingSubcommand => "missing_command",
            ErrorKind::UnknownArgument => "unknown_argument",
            ErrorKind::MissingRequiredArgument => "missing_argument",
            _ => "bad_usage",
        };
        let fix = match suggestion(err) {
            Some(name) => format!("Did you mean `{name}`? Run `spc --help` to see every command."),
            None => "Run `spc --help` to see how to type the command.".to_string(),
        };
        Self {
            code,
            message: clap_message(err),
            fix,
            exit_code: 2,
        }
    }

    pub fn exit_code(&self) -> u8 {
        self.exit_code
    }

    pub fn to_text(&self) -> String {
        format!("error: {}\nfix: {}\n", self.message, self.fix)
    }

    pub fn to_json(&self) -> Value {
        json!({"error": {"code": self.code, "message": self.message, "fix": self.fix}})
    }
}

/// Clap prints the message first, then a blank line, then tips and usage.
fn clap_message(err: &clap::Error) -> String {
    let text = err.to_string();
    let first = text.split("\n\n").next().unwrap_or_default();
    let words: Vec<&str> = first.split_whitespace().collect();
    let message = words.join(" ");
    message
        .strip_prefix("error: ")
        .unwrap_or(&message)
        .to_string()
}

fn suggestion(err: &clap::Error) -> Option<&str> {
    [ContextKind::SuggestedSubcommand, ContextKind::SuggestedArg]
        .into_iter()
        .find_map(|kind| match err.get(kind)? {
            ContextValue::String(name) => Some(name.as_str()),
            ContextValue::Strings(names) => names.first().map(String::as_str),
            _ => None,
        })
}
