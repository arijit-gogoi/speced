//! Finds the item that a command names.

use rusqlite::{Connection, OptionalExtension};

use crate::Error;
use crate::item::{Item, Kind};
use crate::name;

/// Finds an item by its ID or the start of it, `T12`, `token-expiry` or `T12-token-expiry`.
/// Old names work too (V10), and so do removed items.
pub fn find(db: &Connection, wanted: &str) -> Result<Item, Error> {
    // IDs and names have no capital letters, so nothing else looks like a label.
    if let Some(label) = Label::parse(wanted) {
        return label.find(db, wanted);
    }
    let ids: Vec<String> = db
        .prepare(
            "SELECT id FROM item
             WHERE (?1 <> '' AND substr(id, 1, length(?1)) = ?1)
                OR id IN (SELECT item_id FROM item_name WHERE name = ?1)
             ORDER BY kind, number",
        )?
        .query_map([wanted], |row| row.get(0))?
        .collect::<Result<_, _>>()?;
    match ids.as_slice() {
        [] => Err(unknown(wanted)),
        [id] => Item::load(db, id),
        _ => {
            let labels = ids
                .iter()
                .map(|id| Ok(Item::load(db, id)?.label()))
                .collect::<Result<Vec<_>, Error>>()?;
            Err(Error::failure(
                "ambiguous_item",
                format!(
                    "`{wanted}` matches {} items: {}.",
                    labels.len(),
                    labels.join(", ")
                ),
                "Use the label of the item you mean.",
            ))
        }
    }
}

/// Finds an item that a command is about to change.
pub fn find_current(db: &Connection, wanted: &str) -> Result<Item, Error> {
    let item = find(db, wanted)?;
    if item.removed {
        let label = item.label();
        return Err(Error::failure(
            "item_removed",
            format!("{label} was removed, so it cannot change."),
            format!(
                "Run `spc history {label}` to see its text, and `spc add {}` to add a new item.",
                item.kind.as_str()
            ),
        ));
    }
    Ok(item)
}

struct Label<'a> {
    kind: Kind,
    number: i64,
    name: Option<&'a str>,
}

impl<'a> Label<'a> {
    fn parse(text: &'a str) -> Option<Self> {
        let letter = text.chars().next()?;
        let kind = Kind::from_letter(letter)?;
        let rest = &text[letter.len_utf8()..];
        let (number, name) = match rest.split_once('-') {
            Some((number, name)) => (number, Some(name)),
            None => (rest, None),
        };
        if !number.bytes().all(|b| b.is_ascii_digit()) {
            return None;
        }
        Some(Self {
            kind,
            number: number.parse().ok()?,
            name,
        })
    }

    /// The number and the name have to point to the same item (V9).
    fn find(&self, db: &Connection, wanted: &str) -> Result<Item, Error> {
        let by_number = db
            .query_row(
                "SELECT id FROM item WHERE kind = ?1 AND number = ?2",
                (self.kind.as_str(), self.number),
                |row| row.get::<_, String>(0),
            )
            .optional()?
            .map(|id| Item::load(db, &id))
            .transpose()?;
        let Some(name) = self.name else {
            return by_number.ok_or_else(|| unknown(wanted));
        };
        let by_name = name::owner(db, self.kind, name)?;
        let number = format!("{}{}", self.kind.letter(), self.number);
        let (message, fix) = match (by_number, by_name) {
            (Some(a), Some(b)) if a.id == b.id => return Ok(a),
            // A name says more than a number, so it is the better guess.
            (Some(a), Some(b)) => {
                let (a, b) = (a.label(), b.label());
                (
                    format!("{number} is {a}, but the name `{name}` belongs to {b}."),
                    format!("Did you mean `{b}`? If the number is right, use `{a}`."),
                )
            }
            (Some(a), None) => {
                let a = a.label();
                (
                    format!("{number} is {a}, and it never had the name `{name}`."),
                    format!("Did you mean `{a}`?"),
                )
            }
            (None, Some(b)) => {
                let b = b.label();
                (
                    format!("There is no {number}, and the name `{name}` belongs to {b}."),
                    format!("Did you mean `{b}`?"),
                )
            }
            (None, None) => return Err(unknown(wanted)),
        };
        Err(Error::failure("label_mismatch", message, fix))
    }
}

fn unknown(wanted: &str) -> Error {
    Error::failure(
        "unknown_item",
        format!("No item is called `{wanted}`."),
        "Use an ID, a name, or a label with a capital letter, such as T12 or T12-token-expiry.",
    )
}
