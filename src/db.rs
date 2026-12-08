//! Opens the database and brings its schema up to date.

use std::path::Path;
use std::time::Duration;

use rusqlite::{Connection, OpenFlags, Transaction, TransactionBehavior};

use crate::Error;

/// Each step moves the schema one version up. Released steps never change: add a new one instead.
const MIGRATIONS: &[&str] = &[include_str!("migrations/001_items.sql")];

/// How long a call waits while another process writes.
const BUSY_TIMEOUT: Duration = Duration::from_secs(5);

/// Opens the database at `path`, or creates it.
pub fn create(path: &Path) -> Result<Connection, Error> {
    open_with(path, OpenFlags::SQLITE_OPEN_CREATE)
}

/// Opens the database at `path`, which has to exist.
pub fn open(path: &Path) -> Result<Connection, Error> {
    if !path.is_file() {
        return Err(Error::failure(
            "not_initialized",
            format!("There is no database at {}.", path.display()),
            "Run `spc init` to create it.",
        ));
    }
    open_with(path, OpenFlags::empty())
}

fn open_with(path: &Path, extra: OpenFlags) -> Result<Connection, Error> {
    let flags = OpenFlags::SQLITE_OPEN_READ_WRITE | OpenFlags::SQLITE_OPEN_NO_MUTEX | extra;
    let mut db = Connection::open_with_flags(path, flags)?;
    db.busy_timeout(BUSY_TIMEOUT)?;
    db.pragma_update(None, "foreign_keys", true)?;
    migrate(&mut db, MIGRATIONS)?;
    Ok(db)
}

/// Starts a write and keeps other writers out until it ends, so what it checks stays true.
/// Nothing is written unless the caller commits (V5).
pub(crate) fn begin_write(db: &mut Connection) -> Result<Transaction<'_>, Error> {
    Ok(db.transaction_with_behavior(TransactionBehavior::Immediate)?)
}

fn migrate(db: &mut Connection, steps: &[&str]) -> Result<(), Error> {
    if schema_version(db)? == steps.len() {
        return Ok(());
    }
    // Another process may migrate at the same time, so the version is read again under the lock.
    let tx = begin_write(db)?;
    let current = schema_version(&tx)?;
    if current > steps.len() {
        return Err(Error::failure(
            "database_too_new",
            format!(
                "The database has schema version {current}, but this spc knows only version {}.",
                steps.len()
            ),
            "Update spc to the version that last wrote this database.",
        ));
    }
    for step in &steps[current..] {
        tx.execute_batch(step)?;
    }
    tx.pragma_update(None, "user_version", steps.len() as i64)?;
    tx.commit()?;
    Ok(())
}

fn schema_version(db: &Connection) -> Result<usize, Error> {
    let version: u32 = db.pragma_query_value(None, "user_version", |row| row.get(0))?;
    Ok(version as usize)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn migrated(steps: &[&str]) -> Connection {
        let mut db = Connection::open_in_memory().unwrap();
        db.pragma_update(None, "foreign_keys", true).unwrap();
        migrate(&mut db, steps).unwrap();
        db
    }

    fn add_task(db: &Connection, id: &str, number: i64, name: &str) -> rusqlite::Result<usize> {
        db.execute(
            "INSERT INTO item (id, kind, number, name, text, status)
             VALUES (?1, 'task', ?2, ?3, 'first text', 'open')",
            (id, number, name),
        )
    }

    fn count(db: &Connection, sql: &str) -> i64 {
        db.query_row(sql, [], |row| row.get(0)).unwrap()
    }

    #[test]
    fn a_migration_runs_on_an_older_database_and_keeps_its_data() {
        let mut db = migrated(MIGRATIONS);
        add_task(&db, "aaaaaaaa", 1, "parser").unwrap();

        let mut newer = MIGRATIONS.to_vec();
        newer.push("ALTER TABLE item ADD COLUMN extra TEXT NOT NULL DEFAULT 'new';");
        migrate(&mut db, &newer).unwrap();

        assert_eq!(schema_version(&db).unwrap(), newer.len());
        assert_eq!(
            count(
                &db,
                "SELECT count(*) FROM item WHERE name = 'parser' AND extra = 'new'"
            ),
            1
        );
    }

    #[test]
    fn a_failed_migration_changes_nothing() {
        let mut db = migrated(MIGRATIONS);
        let mut broken = MIGRATIONS.to_vec();
        broken.push("CREATE TABLE half (x TEXT); SELECT * FROM missing;");
        assert!(migrate(&mut db, &broken).is_err());
        assert_eq!(schema_version(&db).unwrap(), MIGRATIONS.len());
        assert_eq!(
            count(
                &db,
                "SELECT count(*) FROM sqlite_schema WHERE name = 'half'"
            ),
            0
        );
    }

    #[test]
    fn a_newer_database_is_refused() {
        let mut newer = MIGRATIONS.to_vec();
        newer.push("CREATE TABLE later (x TEXT);");
        let mut db = migrated(&newer);
        let error = migrate(&mut db, MIGRATIONS).unwrap_err();
        assert_eq!(error.code(), "database_too_new");
    }

    #[test]
    fn every_change_keeps_the_earlier_version() {
        let db = migrated(MIGRATIONS);
        add_task(&db, "aaaaaaaa", 1, "parser").unwrap();
        db.execute("UPDATE item SET text = 'second text'", [])
            .unwrap();
        db.execute("UPDATE item SET text = 'second text'", [])
            .unwrap();
        db.execute("UPDATE item SET removed = 1", []).unwrap();

        let versions: Vec<(i64, String, bool)> = db
            .prepare("SELECT seq, text, removed FROM version ORDER BY seq")
            .unwrap()
            .query_map([], |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)))
            .unwrap()
            .collect::<Result<_, _>>()
            .unwrap();
        assert_eq!(
            versions,
            [
                (1, "first text".to_string(), false),
                (2, "second text".to_string(), false),
                (3, "second text".to_string(), true),
            ]
        );
    }

    #[test]
    fn items_and_versions_cannot_be_deleted_or_rewritten() {
        let db = migrated(MIGRATIONS);
        add_task(&db, "aaaaaaaa", 1, "parser").unwrap();
        for sql in [
            "DELETE FROM item",
            "DELETE FROM version",
            "UPDATE version SET text = 'x'",
            "UPDATE item SET id = 'bbbbbbbb'",
            "UPDATE item SET number = 2",
            "UPDATE item SET kind = 'bug'",
        ] {
            assert!(db.execute(sql, []).is_err(), "{sql}");
        }
    }

    #[test]
    fn numbers_and_names_are_not_reused_after_removal() {
        let db = migrated(MIGRATIONS);
        add_task(&db, "aaaaaaaa", 1, "parser").unwrap();
        db.execute("UPDATE item SET name = 'reader'", []).unwrap();
        db.execute("UPDATE item SET removed = 1", []).unwrap();

        assert!(add_task(&db, "bbbbbbbb", 1, "writer").is_err());
        assert!(add_task(&db, "bbbbbbbb", 2, "reader").is_err());
        assert!(add_task(&db, "bbbbbbbb", 2, "parser").is_err());
        assert_eq!(
            count(&db, "SELECT number FROM next_number WHERE kind = 'task'"),
            2
        );
        add_task(&db, "bbbbbbbb", 2, "writer").unwrap();
    }

    #[test]
    fn an_item_can_take_back_its_old_name() {
        let db = migrated(MIGRATIONS);
        add_task(&db, "aaaaaaaa", 1, "parser").unwrap();
        db.execute("UPDATE item SET name = 'reader'", []).unwrap();
        db.execute("UPDATE item SET name = 'parser'", []).unwrap();
        assert_eq!(count(&db, "SELECT count(*) FROM item_name"), 2);
    }

    #[test]
    fn only_tasks_epics_and_bugs_have_a_status() {
        let db = migrated(MIGRATIONS);
        let add = |id: &str, kind: &str, status: Option<&str>| {
            db.execute(
                "INSERT INTO item (id, kind, number, name, text, status)
                 VALUES (?1, ?2, 1, ?1, 'text', ?3)",
                (id, kind, status),
            )
        };
        assert!(add("aaaaaaaa", "task", None).is_err());
        assert!(add("aaaaaaaa", "goal", Some("open")).is_err());
        assert!(add("aaaaaaaa", "bug", Some("claimed")).is_err());
        assert!(add("aaaaaaaa", "wish", None).is_err());
        add("aaaaaaaa", "epic", Some("open")).unwrap();
        add("bbbbbbbb", "goal", None).unwrap();
    }

    #[test]
    fn a_link_needs_two_items_that_exist() {
        let db = migrated(MIGRATIONS);
        add_task(&db, "aaaaaaaa", 1, "parser").unwrap();
        let link = "INSERT INTO link (from_id, type, to_id) VALUES ('aaaaaaaa', 'blocks', ?1)";
        assert!(db.execute(link, ["bbbbbbbb"]).is_err());
        add_task(&db, "bbbbbbbb", 2, "writer").unwrap();
        db.execute(link, ["bbbbbbbb"]).unwrap();
        assert!(
            db.execute(link, ["bbbbbbbb"]).is_err(),
            "the same link twice"
        );
    }
}
