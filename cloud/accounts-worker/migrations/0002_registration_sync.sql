-- Self-registration, device authorization and portable playback state.
ALTER TABLE accounts ADD COLUMN password_salt TEXT;
ALTER TABLE accounts ADD COLUMN password_hash TEXT;
ALTER TABLE accounts ADD COLUMN pending_at INTEGER;
CREATE TABLE auth_limits (
  bucket TEXT PRIMARY KEY NOT NULL,
  window_start INTEGER NOT NULL,
  attempts INTEGER NOT NULL
);
CREATE TABLE device_pairs (
  device_hash TEXT PRIMARY KEY NOT NULL,
  code_hash TEXT NOT NULL UNIQUE,
  device TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  last_poll INTEGER NOT NULL DEFAULT 0,
  account_id TEXT REFERENCES accounts(id) ON DELETE CASCADE,
  consumed_session_hash TEXT
);
CREATE INDEX device_pairs_expiry ON device_pairs(expires_at);
CREATE TABLE portable_state (
  profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  kind TEXT NOT NULL CHECK(kind IN ('progress','watched','favorite')),
  item_key TEXT NOT NULL,
  value_json TEXT NOT NULL,
  version INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY(profile_id,kind,item_key)
);
