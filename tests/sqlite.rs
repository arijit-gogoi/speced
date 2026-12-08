//! Checks the bundled SQLite that `spc` depends on (R3).

use rusqlite::Connection;

#[test]
fn bundled_sqlite_has_full_text_search() {
    let db = Connection::open_in_memory().unwrap();
    db.execute_batch(
        "CREATE VIRTUAL TABLE note USING fts5(body);
         INSERT INTO note VALUES ('tokens expire after 30 minutes');",
    )
    .unwrap();
    let found: i64 = db
        .query_row(
            "SELECT count(*) FROM note WHERE note MATCH 'expire'",
            [],
            |row| row.get(0),
        )
        .unwrap();
    assert_eq!(found, 1);
}
