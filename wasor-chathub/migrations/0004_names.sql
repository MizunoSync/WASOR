CREATE TABLE IF NOT EXISTS player_names (
 user_id INTEGER PRIMARY KEY REFERENCES users(user_id),
 name TEXT NOT NULL COLLATE NOCASE
);
CREATE INDEX IF NOT EXISTS player_names_name ON player_names(name);
CREATE TABLE IF NOT EXISTS legacy_directory (
 username TEXT PRIMARY KEY COLLATE NOCASE,
 original_id INTEGER,
 last_seen TEXT
);
