CREATE TABLE IF NOT EXISTS archive_readers (
 user_id INTEGER PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE CHECK(user_id < 0)
);
CREATE TABLE IF NOT EXISTS hidden_names (
 user_id INTEGER PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE
);
CREATE VIEW IF NOT EXISTS visible_names AS
 SELECT user_id,name FROM player_names WHERE NOT EXISTS
 (SELECT 1 FROM hidden_names h WHERE h.user_id=player_names.user_id);
