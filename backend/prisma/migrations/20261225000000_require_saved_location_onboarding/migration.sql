BEGIN;

-- Align all active accounts so location_onboarding_completed reflects actual saved locations.
UPDATE users u
SET location_onboarding_completed = EXISTS (
  SELECT 1 FROM saved_locations sl WHERE sl.user_id = u.id
)
WHERE u.status = 'active'
  AND u.location_onboarding_completed IS DISTINCT FROM EXISTS (
    SELECT 1 FROM saved_locations sl WHERE sl.user_id = u.id
  );

CREATE FUNCTION v2_sync_location_onboarding_on_delete() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM saved_locations WHERE user_id = OLD.user_id) THEN
    UPDATE users
    SET location_onboarding_completed = false, updated_at = statement_timestamp()
    WHERE id = OLD.user_id AND status = 'active' AND location_onboarding_completed;
  END IF;
  RETURN NULL;
END $$;

CREATE TRIGGER sync_location_onboarding_on_delete
  AFTER DELETE ON saved_locations FOR EACH ROW
  EXECUTE FUNCTION v2_sync_location_onboarding_on_delete();

COMMIT;
