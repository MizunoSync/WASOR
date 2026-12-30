PRAGMA foreign_keys=ON;
CREATE TABLE IF NOT EXISTS users (
 user_id INTEGER PRIMARY KEY, username TEXT NOT NULL COLLATE NOCASE UNIQUE,
 role TEXT NOT NULL DEFAULT 'member' CHECK(role IN ('member','moderator','admin')),
 consent INTEGER NOT NULL DEFAULT 1 CHECK(consent IN (0,1)),
 registered_at INTEGER NOT NULL DEFAULT (unixepoch()),
 last_seen INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS credentials (
 token_hash TEXT PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
 expires_at INTEGER NOT NULL, revoked INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS credentials_user ON credentials(user_id);
CREATE TABLE IF NOT EXISTS messages (
 id INTEGER PRIMARY KEY AUTOINCREMENT, room TEXT NOT NULL,
 user_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
 message TEXT NOT NULL, created_at INTEGER NOT NULL DEFAULT (unixepoch()),
 deleted INTEGER NOT NULL DEFAULT 0,
 nonce TEXT NOT NULL, UNIQUE(user_id,nonce)
);
CREATE INDEX IF NOT EXISTS messages_room_id ON messages(room,id);
CREATE INDEX IF NOT EXISTS messages_deleted ON messages(room,deleted,id);
CREATE TABLE IF NOT EXISTS user_history (
 id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
 logged_at INTEGER NOT NULL DEFAULT (unixepoch()), event TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS history_id ON user_history(id DESC);
CREATE TABLE IF NOT EXISTS moderation_log (
 id INTEGER PRIMARY KEY AUTOINCREMENT, actor INTEGER NOT NULL, message_id INTEGER NOT NULL,
 created_at INTEGER NOT NULL DEFAULT (unixepoch())
);
