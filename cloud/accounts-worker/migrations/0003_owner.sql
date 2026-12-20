-- Owner role is granted only by the root administrator, never by registration.
ALTER TABLE accounts ADD COLUMN is_owner INTEGER NOT NULL DEFAULT 0 CHECK(is_owner IN (0,1));
CREATE UNIQUE INDEX only_one_owner ON accounts(is_owner) WHERE is_owner=1;
-- Existing sessions, invitations and TV pairing are non-administrative.
ALTER TABLE sessions ADD COLUMN password_login INTEGER NOT NULL DEFAULT 0 CHECK(password_login IN (0,1));
