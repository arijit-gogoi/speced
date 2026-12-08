//! The commands that add and change items. Each one looks, checks and writes in one transaction.

use std::path::Path;

use rusqlite::Connection;
use serde_json::json;

use crate::item::{self, Item, Kind};
use crate::repo::Repo;
use crate::{Error, Output, db, lookup, name};

pub fn add(dir: &Path, kind: Kind, text: &str, name: Option<&str>) -> Result<Output, Error> {
    let name = match name {
        Some(name) => {
            name::check(name)?;
            name.to_string()
        }
        None => name::from_text(text)?,
    };
    let mut db = open(dir)?;
    let tx = db::begin_write(&mut db)?;
    if let Some(owner) = name::owner(&tx, kind, &name)? {
        let fix = "Give another name with `--name`.";
        return Err(name::taken(&name, &owner, fix));
    }
    let id = item::new_id(&tx)?;
    let status = kind.is_work().then_some("open");
    tx.execute(
        "INSERT INTO item (id, kind, number, name, text, status)
         SELECT ?1, kind, number, ?3, ?4, ?5 FROM next_number WHERE kind = ?2",
        (&id, kind.as_str(), &name, text, status),
    )?;
    let item = Item::load(&tx, &id)?;
    tx.commit()?;
    Ok(Output {
        text: format!("Added {}\n", item.title()),
        json: json!({"item": item.to_json()}),
    })
}

pub fn edit(dir: &Path, wanted: &str, text: &str) -> Result<Output, Error> {
    let mut db = open(dir)?;
    let tx = db::begin_write(&mut db)?;
    let old = lookup::find_current(&tx, wanted)?;
    tx.execute("UPDATE item SET text = ?2 WHERE id = ?1", (&old.id, text))?;
    let item = Item::load(&tx, &old.id)?;
    tx.commit()?;
    let changed = old.text != item.text;
    Ok(Output {
        text: if changed {
            format!("Changed {}\n", item.title())
        } else {
            format!("{} already has this text\n", item.title())
        },
        json: json!({"item": item.to_json(), "changed": changed}),
    })
}

pub fn rename(dir: &Path, wanted: &str, name: &str) -> Result<Output, Error> {
    name::check(name)?;
    let mut db = open(dir)?;
    let tx = db::begin_write(&mut db)?;
    let old = lookup::find_current(&tx, wanted)?;
    // An item may go back to one of its own old names.
    if let Some(owner) = name::owner(&tx, old.kind, name)?.filter(|owner| owner.id != old.id) {
        return Err(name::taken(name, &owner, "Choose another name."));
    }
    tx.execute("UPDATE item SET name = ?2 WHERE id = ?1", (&old.id, name))?;
    let item = Item::load(&tx, &old.id)?;
    tx.commit()?;
    let changed = old.name != item.name;
    Ok(Output {
        text: if changed {
            format!("Renamed {} to {}\n", old.label(), item.title())
        } else {
            format!("{} already has this name\n", item.title())
        },
        json: json!({"item": item.to_json(), "changed": changed}),
    })
}

/// The tests of an invariant count as links.
pub fn remove(dir: &Path, wanted: &str) -> Result<Output, Error> {
    let mut db = open(dir)?;
    let tx = db::begin_write(&mut db)?;
    let id = lookup::find_current(&tx, wanted)?.id;
    tx.execute("UPDATE item SET removed = 1 WHERE id = ?1", [&id])?;
    let links = tx.execute(
        "UPDATE link SET removed_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
         WHERE removed_at IS NULL AND (from_id = ?1 OR to_id = ?1)",
        [&id],
    )? + tx.execute(
        "UPDATE test SET removed_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
         WHERE removed_at IS NULL AND invariant_id = ?1",
        [&id],
    )?;
    tx.execute("DELETE FROM claim WHERE task_id = ?1", [&id])?;
    let item = Item::load(&tx, &id)?;
    tx.commit()?;
    let mut text = format!("Removed {}\n", item.title());
    if links > 0 {
        text.push_str(&format!("Links removed with it: {links}\n"));
    }
    Ok(Output {
        text,
        json: json!({"item": item.to_json(), "links_removed": links}),
    })
}

pub fn note(dir: &Path, wanted: &str, text: &str) -> Result<Output, Error> {
    let mut db = open(dir)?;
    let tx = db::begin_write(&mut db)?;
    let item = lookup::find_current(&tx, wanted)?;
    if !item.kind.is_work() {
        return Err(Error::failure(
            "no_notes",
            format!(
                "{} cannot have notes. Only tasks, epics and bugs can.",
                item.label()
            ),
            "Add the note to a task, an epic or a bug, or change the text with `spc edit`.",
        ));
    }
    let added_at: String = tx.query_row(
        "INSERT INTO note (item_id, text) VALUES (?1, ?2) RETURNING added_at",
        (&item.id, text),
        |row| row.get(0),
    )?;
    tx.commit()?;
    Ok(Output {
        text: format!("Added a note to {}\n", item.title()),
        json: json!({"item": item.to_json(), "note": {"text": text, "added_at": added_at}}),
    })
}

fn open(dir: &Path) -> Result<Connection, Error> {
    Repo::find(dir)?.open_database()
}
