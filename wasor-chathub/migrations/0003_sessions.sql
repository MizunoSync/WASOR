-- Run after 0001_init.sql. Guest identities have negative user IDs and cannot impersonate Roblox users.
CREATE TABLE IF NOT EXISTS guest_sessions (
 user_id INTEGER PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
 enrollment TEXT NOT NULL UNIQUE,
 access_hash TEXT NOT NULL UNIQUE,
 refresh_hash TEXT NOT NULL UNIQUE,
 expires_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS guest_sessions_expiry ON guest_sessions(expires_at);
