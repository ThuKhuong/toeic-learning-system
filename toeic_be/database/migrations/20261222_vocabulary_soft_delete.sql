-- Hide shared vocabulary from active admin and learner lists without
-- removing question references or user learning history.
ALTER TABLE vocabulary ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMP;
