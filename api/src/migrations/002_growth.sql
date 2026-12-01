-- Phase 2: donation records, badges, reminders, report moderation.

CREATE TABLE donations (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  donated_on DATE NOT NULL,
  kind TEXT NOT NULL DEFAULT 'whole_blood',
  note TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_donations_user ON donations (user_id, donated_on DESC);

CREATE TABLE user_badges (
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  badge_key TEXT NOT NULL,
  awarded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, badge_key)
);

ALTER TABLE users ADD COLUMN is_moderator BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE consent_settings ADD COLUMN reminder_interval_days INTEGER;

ALTER TABLE reports
  ADD COLUMN status TEXT NOT NULL DEFAULT 'open',
  ADD COLUMN case_id TEXT REFERENCES cases(id) ON DELETE SET NULL,
  ADD COLUMN resolved_at TIMESTAMPTZ,
  ADD COLUMN resolved_by TEXT REFERENCES users(id) ON DELETE SET NULL;
