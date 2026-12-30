CREATE TABLE IF NOT EXISTS legacy_activity (
 username TEXT PRIMARY KEY COLLATE NOCASE REFERENCES legacy_directory(username),
 executor TEXT NOT NULL,
 current_game TEXT NOT NULL,
 place_id INTEGER NOT NULL,
 last_seen TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS legacy_activity_order ON legacy_activity(last_seen DESC,username);
CREATE INDEX IF NOT EXISTS legacy_activity_place ON legacy_activity(place_id);
