//! Short names, such as `token-expiry`.

use rusqlite::{Connection, OptionalExtension};

use crate::Error;
use crate::item::{Item, Kind};

const WORDS: usize = 5;

/// Makes a name from the first words of a text.
pub fn from_text(text: &str) -> Result<String, Error> {
    let text = text.replace(['\'', '’'], "").to_lowercase();
    let words: Vec<&str> = text
        .split(|c: char| !c.is_alphanumeric())
        .filter(|word| !word.is_empty() && word.is_ascii())
        .take(WORDS)
        .collect();
    if words.is_empty() {
        return Err(Error::failure(
            "no_name",
            "The text has no words that can make a name.",
            "Give a name with `--name`, such as `--name token-expiry`.",
        ));
    }
    Ok(words.join("-"))
}

pub fn check(name: &str) -> Result<(), Error> {
    let is_good = name.split('-').all(|word| {
        !word.is_empty()
            && word
                .bytes()
                .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit())
    });
    if is_good {
        return Ok(());
    }
    let example = from_text(name).unwrap_or_else(|_| "token-expiry".to_string());
    Err(Error::failure(
        "bad_name",
        format!("`{name}` cannot be a name."),
        format!(
            "Use lowercase letters and digits, with single hyphens between words, such as `{example}`."
        ),
    ))
}

/// Finds the item of this kind that has the name now or had it before (V3).
pub fn owner(db: &Connection, kind: Kind, name: &str) -> Result<Option<Item>, Error> {
    let id: Option<String> = db
        .query_row(
            "SELECT item_id FROM item_name WHERE kind = ?1 AND name = ?2",
            (kind.as_str(), name),
            |row| row.get(0),
        )
        .optional()?;
    id.map(|id| Item::load(db, &id)).transpose()
}

pub fn taken(name: &str, owner: &Item, fix: &str) -> Error {
    let label = owner.label();
    let message = if owner.name != name {
        format!("`{name}` is an old name of {label}, and names are not reused.")
    } else if owner.removed {
        format!("`{name}` is the name of {label}, which was removed, and names are not reused.")
    } else {
        format!("`{name}` is the name of {label}.")
    };
    Error::failure("name_taken", message, fix)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_name_comes_from_the_first_five_words() {
        for (text, name) in [
            ("Parse the config file", "parse-the-config-file"),
            ("One two three four five six", "one-two-three-four-five"),
            ("`spc done` doesn't close T12.", "spc-done-doesnt-close-t12"),
            ("--exact: needs  a path", "exact-needs-a-path"),
            ("Café menu", "menu"),
        ] {
            assert_eq!(from_text(text).unwrap(), name);
            check(name).unwrap();
        }
        assert_eq!(from_text("日本 ...").unwrap_err().code(), "no_name");
    }

    #[test]
    fn a_bad_name_is_refused() {
        for name in ["", "-", "-a", "a-", "a--b", "Token", "a b", "a_b", "é"] {
            assert_eq!(check(name).unwrap_err().code(), "bad_name", "{name}");
        }
    }
}
