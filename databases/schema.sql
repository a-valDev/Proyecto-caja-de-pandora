PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TABLE IF NOT EXISTS vaults (
  id INTEGER PRIMARY KEY,
  path TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK(length(path) BETWEEN 1 AND 4096),
  name TEXT NOT NULL CHECK(length(name) BETWEEN 1 AND 255),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  last_verified_at TEXT,
  last_restored_at TEXT
);
CREATE TABLE IF NOT EXISTS visibility_items (
  id INTEGER PRIMARY KEY,
  path TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK(length(path) BETWEEN 1 AND 4096),
  name TEXT NOT NULL CHECK(length(name) BETWEEN 1 AND 255),
  hidden INTEGER NOT NULL CHECK(hidden IN (0,1)),
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE TABLE IF NOT EXISTS activity (
  id TEXT PRIMARY KEY CHECK(length(id) BETWEEN 16 AND 64),
  operation TEXT NOT NULL CHECK(operation IN ('create','verify','list','extract','hide','show','forget_vault','forget_visibility')),
  target TEXT NOT NULL CHECK(length(target) BETWEEN 1 AND 4096),
  state TEXT NOT NULL CHECK(state IN ('processing','success','failed','unknown')),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  finished_at TEXT
);
CREATE INDEX IF NOT EXISTS idx_activity_time ON activity(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_activity_state ON activity(state);
PRAGMA user_version = 1;
COMMIT;
