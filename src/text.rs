//! Reads the text of an item or a note.

use std::io::Read;

use crate::Error;

/// Takes the text from the argument, or from stdin when the argument is `-`.
pub fn read(argument: String) -> Result<String, Error> {
    if argument != "-" {
        return clean(&argument);
    }
    let mut bytes = Vec::new();
    std::io::stdin().read_to_end(&mut bytes).map_err(|err| {
        Error::failure(
            "stdin_failed",
            format!("Cannot read the text from stdin: {err}"),
            "Pipe the text into spc, or give it as an argument.",
        )
    })?;
    let text = String::from_utf8(bytes).map_err(|_| {
        Error::failure(
            "not_utf8",
            "The text on stdin is not UTF-8.",
            "Save the text as UTF-8 and pipe it again.",
        )
    })?;
    clean(&text)
}

/// Shells add line endings and byte order marks to piped text. They are not part of it.
fn clean(text: &str) -> Result<String, Error> {
    let text = text.trim_start_matches('\u{feff}').replace("\r\n", "\n");
    let text = text.trim();
    if text.is_empty() {
        return Err(Error::failure(
            "empty_text",
            "The text is empty.",
            "Give the text in quotes, or give `-` and pipe the text into spc.",
        ));
    }
    Ok(text.to_string())
}
