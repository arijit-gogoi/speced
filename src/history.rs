//! `spc history`

use std::path::Path;

use rusqlite::{Connection, Row};
use serde_json::{Value, json};

use crate::item::Item;
use crate::repo::Repo;
use crate::{Error, Output, lookup};

struct Version {
    name: String,
    text: String,
    status: Option<String>,
    removed: bool,
    changed_at: String,
}

/// A link to another item or to a test, such as `T1-parser cites V3-ids`.
struct Link {
    link: String,
    added_at: String,
    removed_at: Option<String>,
}

struct Note {
    text: String,
    added_at: String,
}

pub fn run(dir: &Path, wanted: &str) -> Result<Output, Error> {
    let mut db = Repo::find(dir)?.open_database()?;
    // One transaction, so every part shows the same moment.
    let tx = db.transaction()?;
    let item = lookup::find(&tx, wanted)?;
    let versions = versions(&tx, &item)?;
    let links = links(&tx, &item)?;
    let notes = notes(&tx, &item)?;
    Ok(Output {
        text: to_text(&item, &versions, &links, &notes),
        json: to_json(&item, &versions, &links, &notes),
    })
}

fn versions(db: &Connection, item: &Item) -> Result<Vec<Version>, Error> {
    let sql = "SELECT name, text, status, removed, changed_at
               FROM version WHERE item_id = ?1 ORDER BY seq";
    rows(db, sql, item, |row| {
        Ok(Version {
            name: row.get(0)?,
            text: row.get(1)?,
            status: row.get(2)?,
            removed: row.get(3)?,
            changed_at: row.get(4)?,
        })
    })
}

fn links(db: &Connection, item: &Item) -> Result<Vec<Link>, Error> {
    let sql = "SELECT from_id, type, to_id, added_at, removed_at
               FROM link WHERE from_id = ?1 OR to_id = ?1 ORDER BY id";
    let found: Vec<([String; 3], String, Option<String>)> = rows(db, sql, item, |row| {
        Ok((
            [row.get(0)?, row.get(1)?, row.get(2)?],
            row.get(3)?,
            row.get(4)?,
        ))
    })?;
    let mut links = Vec::new();
    for ([from, link_type, to], added_at, removed_at) in found {
        let from = Item::load(db, &from)?.label();
        let to = Item::load(db, &to)?.label();
        links.push(Link {
            link: format!("{from} {link_type} {to}"),
            added_at,
            removed_at,
        });
    }
    let sql = "SELECT runner || ':' || name, added_at, removed_at
               FROM test WHERE invariant_id = ?1 ORDER BY id";
    links.extend(rows(db, sql, item, |row| {
        let test: String = row.get(0)?;
        Ok(Link {
            link: format!("{} proven by {test}", item.label()),
            added_at: row.get(1)?,
            removed_at: row.get(2)?,
        })
    })?);
    Ok(links)
}

fn notes(db: &Connection, item: &Item) -> Result<Vec<Note>, Error> {
    let sql = "SELECT text, added_at FROM note WHERE item_id = ?1 ORDER BY id";
    rows(db, sql, item, |row| {
        Ok(Note {
            text: row.get(0)?,
            added_at: row.get(1)?,
        })
    })
}

fn rows<T>(
    db: &Connection,
    sql: &str,
    item: &Item,
    read: impl FnMut(&Row<'_>) -> rusqlite::Result<T>,
) -> Result<Vec<T>, Error> {
    let mut query = db.prepare(sql)?;
    let rows = query.query_map([&item.id], read)?;
    Ok(rows.collect::<Result<_, _>>()?)
}

fn to_text(item: &Item, versions: &[Version], links: &[Link], notes: &[Note]) -> String {
    let mut entries: Vec<(&str, String)> = Vec::new();
    if let Some(first) = versions.first() {
        let added = format!("added as {}: {}", first.name, first.text);
        entries.push((&first.changed_at, added));
    }
    for pair in versions.windows(2) {
        for change in changes(&pair[0], &pair[1]) {
            entries.push((&pair[1].changed_at, change));
        }
    }
    for link in links {
        entries.push((&link.added_at, format!("linked: {}", link.link)));
        if let Some(removed_at) = &link.removed_at {
            entries.push((removed_at, format!("unlinked: {}", link.link)));
        }
    }
    for note in notes {
        entries.push((&note.added_at, format!("note: {}", note.text)));
    }
    // Entries from the same second stay in the order above.
    entries.sort_by_key(|(at, _)| *at);

    let mut text = format!("{}\n", item.title());
    for (at, what) in entries {
        // Later lines of a text are indented, so they cannot look like another entry.
        text.push_str(&format!("{at}  {}\n", what.replace('\n', "\n    ")));
    }
    text
}

fn changes(old: &Version, new: &Version) -> Vec<String> {
    let mut changes = Vec::new();
    if old.name != new.name {
        changes.push(format!("renamed: {} to {}", old.name, new.name));
    }
    if old.text != new.text {
        changes.push(format!("text: {}", new.text));
    }
    if let Some(status) = new.status.as_ref().filter(|_| old.status != new.status) {
        changes.push(format!("status: {status}"));
    }
    if new.removed && !old.removed {
        changes.push("removed".to_string());
    }
    changes
}

fn to_json(item: &Item, versions: &[Version], links: &[Link], notes: &[Note]) -> Value {
    let versions = versions.iter().map(|version| {
        json!({
            "name": version.name,
            "text": version.text,
            "status": version.status,
            "removed": version.removed,
            "changed_at": version.changed_at,
        })
    });
    let links = links.iter().map(|link| {
        json!({
            "link": link.link,
            "added_at": link.added_at,
            "removed_at": link.removed_at,
        })
    });
    let notes = notes
        .iter()
        .map(|note| json!({"text": note.text, "added_at": note.added_at}));
    json!({
        "item": item.to_json(),
        "versions": versions.collect::<Vec<_>>(),
        "links": links.collect::<Vec<_>>(),
        "notes": notes.collect::<Vec<_>>(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn history_is_in_order_of_time() {
        let db = crate::db::create(Path::new(":memory:")).unwrap();
        db.execute(
            "INSERT INTO item (id, kind, number, name, text, status)
             VALUES ('abcdefgh', 'task', 1, 'parser', 'y', 'open')",
            [],
        )
        .unwrap();
        let item = Item::load(&db, "abcdefgh").unwrap();
        let version = |text: &str, changed_at: &str| Version {
            name: "parser".to_string(),
            text: text.to_string(),
            status: None,
            removed: false,
            changed_at: changed_at.to_string(),
        };
        let versions = [
            version("x", "2000-01-01T00:00:00Z"),
            version("y", "2000-01-03T00:00:00Z"),
        ];
        let note = Note {
            text: "one\ntwo".to_string(),
            added_at: "2000-01-02T00:00:00Z".to_string(),
        };
        let text = to_text(&item, &versions, &[], &[note]);
        assert_eq!(
            text.lines().collect::<Vec<_>>(),
            [
                "T1-parser (a)",
                "2000-01-01T00:00:00Z  added as parser: x",
                "2000-01-02T00:00:00Z  note: one",
                "    two",
                "2000-01-03T00:00:00Z  text: y",
            ]
        );
    }
}
