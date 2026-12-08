//! Items, their kinds and the ways to show them.

use clap::ValueEnum;
use rusqlite::Connection;
use rusqlite::types::{FromSql, FromSqlError, FromSqlResult, ValueRef};
use serde_json::{Value, json};

use crate::Error;

#[derive(Clone, Copy, Debug, PartialEq, Eq, ValueEnum)]
pub enum Kind {
    Goal,
    Constraint,
    Interface,
    Research,
    Invariant,
    Epic,
    Task,
    Bug,
}

impl Kind {
    /// The name in the database and on the command line.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Goal => "goal",
            Self::Constraint => "constraint",
            Self::Interface => "interface",
            Self::Research => "research",
            Self::Invariant => "invariant",
            Self::Epic => "epic",
            Self::Task => "task",
            Self::Bug => "bug",
        }
    }

    /// The first letter of a label.
    pub fn letter(self) -> char {
        match self {
            Self::Goal => 'G',
            Self::Constraint => 'C',
            Self::Interface => 'I',
            Self::Research => 'R',
            Self::Invariant => 'V',
            Self::Epic => 'E',
            Self::Task => 'T',
            Self::Bug => 'B',
        }
    }

    pub fn from_letter(letter: char) -> Option<Self> {
        Self::find(|kind| kind.letter() == letter)
    }

    /// Epics, tasks and bugs are work. They have a status and notes.
    pub fn is_work(self) -> bool {
        matches!(self, Self::Epic | Self::Task | Self::Bug)
    }

    fn find(test: impl Fn(Self) -> bool) -> Option<Self> {
        Self::value_variants()
            .iter()
            .copied()
            .find(|kind| test(*kind))
    }
}

impl FromSql for Kind {
    fn column_result(value: ValueRef<'_>) -> FromSqlResult<Self> {
        let name = value.as_str()?;
        Self::find(|kind| kind.as_str() == name).ok_or(FromSqlError::InvalidType)
    }
}

/// An item as it is now. Removed items can still be loaded.
#[derive(Debug)]
pub struct Item {
    pub id: String,
    pub kind: Kind,
    pub number: i64,
    pub name: String,
    pub text: String,
    /// `open`, `claimed` or `done`, for the kinds that have a status.
    pub status: Option<String>,
    pub removed: bool,
    /// The shortest start of the ID that finds only this item.
    short_id: String,
}

impl Item {
    /// Loads an item by its full ID.
    pub fn load(db: &Connection, id: &str) -> Result<Self, Error> {
        let short_id = short_id(db, id)?;
        Ok(db.query_row(
            "SELECT kind, number, name, text, removed,
                    CASE WHEN status = 'open' AND EXISTS (SELECT 1 FROM claim WHERE task_id = id)
                        THEN 'claimed' ELSE status END
             FROM item WHERE id = ?1",
            [id],
            |row| {
                Ok(Self {
                    id: id.to_string(),
                    kind: row.get(0)?,
                    number: row.get(1)?,
                    name: row.get(2)?,
                    text: row.get(3)?,
                    removed: row.get(4)?,
                    status: row.get(5)?,
                    short_id,
                })
            },
        )?)
    }

    /// Such as `T12-token-expiry`.
    pub fn label(&self) -> String {
        format!("{}{}-{}", self.kind.letter(), self.number, self.name)
    }

    /// The label and the short ID, such as `T12-token-expiry (k7f)`.
    pub fn title(&self) -> String {
        format!("{} ({})", self.label(), self.short_id)
    }

    pub fn to_json(&self) -> Value {
        json!({
            "id": self.id,
            "label": self.label(),
            "kind": self.kind.as_str(),
            "number": self.number,
            "name": self.name,
            "text": self.text,
            "status": self.status,
            "removed": self.removed,
        })
    }
}

/// Makes an ID that no item has. Letters and digits that look alike are left out.
pub fn new_id(db: &Connection) -> Result<String, Error> {
    const ALPHABET: &[u8; 32] = b"abcdefghijkmnpqrstuvwxyz23456789";
    loop {
        let random: [u8; 8] = db.query_row("SELECT randomblob(8)", [], |row| row.get(0))?;
        let id: String = random
            .iter()
            .map(|byte| char::from(ALPHABET[usize::from(byte % 32)]))
            .collect();
        if !exists(db, "SELECT EXISTS (SELECT 1 FROM item WHERE id = ?1)", &id)? {
            return Ok(id);
        }
    }
}

/// In sorted order, the IDs that share the longest start with this one are right beside it.
fn short_id(db: &Connection, id: &str) -> Result<String, Error> {
    let (before, after): (Option<String>, Option<String>) = db.query_row(
        "SELECT (SELECT max(id) FROM item WHERE id < ?1), (SELECT min(id) FROM item WHERE id > ?1)",
        [id],
        |row| Ok((row.get(0)?, row.get(1)?)),
    )?;
    let shared = [before, after]
        .iter()
        .flatten()
        .map(|other| {
            let same = id.bytes().zip(other.bytes()).take_while(|(a, b)| a == b);
            same.count()
        })
        .max()
        .unwrap_or(0);
    for length in shared + 1..id.len() {
        let start = &id[..length];
        // A name can look like the start of an ID.
        let is_name = "SELECT EXISTS (SELECT 1 FROM item_name WHERE name = ?1)";
        if !exists(db, is_name, start)? {
            return Ok(start.to_string());
        }
    }
    Ok(id.to_string())
}

fn exists(db: &Connection, sql: &str, value: &str) -> Result<bool, Error> {
    Ok(db.query_row(sql, [value], |row| row.get(0))?)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn database(items: &[(&str, &str)]) -> Connection {
        let db = crate::db::create(std::path::Path::new(":memory:")).unwrap();
        for (number, (id, name)) in (1..).zip(items) {
            db.execute(
                "INSERT INTO item (id, kind, number, name, text) VALUES (?1, 'goal', ?2, ?3, 'x')",
                (id, number, name),
            )
            .unwrap();
        }
        db
    }

    #[test]
    fn a_short_id_finds_only_its_item() {
        let db = database(&[
            ("abcdefgh", "one"),
            ("abcxefgh", "two"),
            ("abzzzzzz", "three"),
            ("mnpqrstu", "m"),
        ]);
        assert_eq!(short_id(&db, "abcdefgh").unwrap(), "abcd");
        assert_eq!(short_id(&db, "abcxefgh").unwrap(), "abcx");
        assert_eq!(short_id(&db, "abzzzzzz").unwrap(), "abz");
        assert_eq!(short_id(&db, "mnpqrstu").unwrap(), "mn", "`m` is a name");
    }

    #[test]
    fn new_ids_have_eight_lowercase_characters() {
        let db = database(&[]);
        let id = new_id(&db).unwrap();
        assert_eq!(id.len(), 8);
        assert!(
            id.bytes()
                .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit())
        );
        assert_ne!(id, new_id(&db).unwrap());
    }
}
