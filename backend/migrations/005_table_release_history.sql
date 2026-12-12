BEGIN;

ALTER TABLE restaurant_tables
    ADD COLUMN IF NOT EXISTS released_at TIMESTAMPTZ NULL;

-- A table that is currently free has already been released. Use its last
-- status update as the cutoff so old paid bills start in history.
UPDATE restaurant_tables
SET released_at = updated_at
WHERE status = 'free'
  AND released_at IS NULL;

COMMIT;
