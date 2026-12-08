-- The current state of every item. Removed items stay here, so their IDs, numbers and names are
-- never given to another item (V3).
CREATE TABLE item (
    id      TEXT    NOT NULL PRIMARY KEY CHECK (length(id) = 8),
    kind    TEXT    NOT NULL CHECK (kind IN (
                'goal', 'constraint', 'interface', 'research',
                'invariant', 'epic', 'task', 'bug')),
    number  INTEGER NOT NULL CHECK (number > 0),
    name    TEXT    NOT NULL CHECK (name <> ''),
    text    TEXT    NOT NULL,
    -- A claimed task is an open task with a row in `claim`.
    status  TEXT    CHECK (CASE WHEN kind IN ('epic', 'task', 'bug')
                THEN status IS NOT NULL AND status IN ('open', 'done')
                ELSE status IS NULL END),
    removed INTEGER NOT NULL DEFAULT 0 CHECK (removed IN (0, 1)),
    UNIQUE (kind, number)
) STRICT;

-- The next free number of each kind. A restored database can start above its highest item.
CREATE TABLE next_number (
    kind   TEXT    NOT NULL PRIMARY KEY,
    number INTEGER NOT NULL
) STRICT;

INSERT INTO next_number (kind, number) VALUES
    ('goal', 1), ('constraint', 1), ('interface', 1), ('research', 1),
    ('invariant', 1), ('epic', 1), ('task', 1), ('bug', 1);

-- Every name an item has had, so an old name still finds it (V10).
CREATE TABLE item_name (
    kind    TEXT NOT NULL,
    name    TEXT NOT NULL,
    item_id TEXT NOT NULL REFERENCES item (id),
    PRIMARY KEY (kind, name)
) STRICT;

-- Every version of every item, with the current one last (V7). Triggers write it, so no command
-- can change an item and forget its history.
CREATE TABLE version (
    item_id    TEXT    NOT NULL REFERENCES item (id),
    seq        INTEGER NOT NULL,
    name       TEXT    NOT NULL,
    text       TEXT    NOT NULL,
    status     TEXT,
    removed    INTEGER NOT NULL,
    changed_at TEXT    NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now')),
    PRIMARY KEY (item_id, seq)
) STRICT;

CREATE TRIGGER item_added AFTER INSERT ON item BEGIN
    INSERT INTO item_name (kind, name, item_id) VALUES (NEW.kind, NEW.name, NEW.id);
    INSERT INTO version (item_id, seq, name, text, status, removed)
        VALUES (NEW.id, 1, NEW.name, NEW.text, NEW.status, NEW.removed);
    UPDATE next_number SET number = max(number, NEW.number + 1) WHERE kind = NEW.kind;
END;

CREATE TRIGGER item_changed AFTER UPDATE ON item
WHEN (OLD.name, OLD.text, OLD.status, OLD.removed)
    IS NOT (NEW.name, NEW.text, NEW.status, NEW.removed)
BEGIN
    -- Going back to one of its own old names is fine. Taking another item's name is not.
    INSERT INTO item_name (kind, name, item_id)
        SELECT NEW.kind, NEW.name, NEW.id
        WHERE NOT EXISTS (
            SELECT 1 FROM item_name
            WHERE kind = NEW.kind AND name = NEW.name AND item_id = NEW.id);
    INSERT INTO version (item_id, seq, name, text, status, removed)
        SELECT NEW.id, max(seq) + 1, NEW.name, NEW.text, NEW.status, NEW.removed
        FROM version WHERE item_id = NEW.id;
END;

CREATE TRIGGER item_identity_is_permanent BEFORE UPDATE ON item
WHEN (OLD.id, OLD.kind, OLD.number) IS NOT (NEW.id, NEW.kind, NEW.number)
BEGIN
    SELECT RAISE(ABORT, 'the ID, kind and number of an item never change');
END;

CREATE TRIGGER item_is_permanent BEFORE DELETE ON item BEGIN
    SELECT RAISE(ABORT, 'items are marked as removed, never deleted');
END;

CREATE TRIGGER version_is_permanent BEFORE DELETE ON version BEGIN
    SELECT RAISE(ABORT, 'versions are never deleted');
END;

CREATE TRIGGER version_never_changes BEFORE UPDATE ON version BEGIN
    SELECT RAISE(ABORT, 'versions never change');
END;

-- Removed links keep their row, so history can show them.
CREATE TABLE link (
    id         INTEGER PRIMARY KEY,
    from_id    TEXT NOT NULL REFERENCES item (id),
    type       TEXT NOT NULL CHECK (type IN (
                   'contains', 'cites', 'blocks', 'parent-of',
                   'caught-by', 'found-in', 'replaces')),
    to_id      TEXT NOT NULL REFERENCES item (id),
    added_at   TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now')),
    removed_at TEXT,
    CHECK (from_id <> to_id)
) STRICT;

CREATE UNIQUE INDEX link_current ON link (from_id, type, to_id) WHERE removed_at IS NULL;
CREATE INDEX link_current_to ON link (to_id, type) WHERE removed_at IS NULL;

-- The tests that prove an invariant.
CREATE TABLE test (
    id           INTEGER PRIMARY KEY,
    invariant_id TEXT NOT NULL REFERENCES item (id),
    runner       TEXT NOT NULL,
    name         TEXT NOT NULL,
    added_at     TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now')),
    removed_at   TEXT
) STRICT;

CREATE UNIQUE INDEX test_current ON test (invariant_id, runner, name) WHERE removed_at IS NULL;

CREATE TABLE note (
    id       INTEGER PRIMARY KEY,
    item_id  TEXT NOT NULL REFERENCES item (id),
    text     TEXT NOT NULL,
    added_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
) STRICT;

CREATE INDEX note_item ON note (item_id);

-- The primary key allows one claim per task (V6). Claims are never exported.
CREATE TABLE claim (
    task_id    TEXT NOT NULL PRIMARY KEY REFERENCES item (id),
    claimed_by TEXT NOT NULL,
    claimed_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
) STRICT;
