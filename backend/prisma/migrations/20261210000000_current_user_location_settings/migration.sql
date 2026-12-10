-- Existing visibility and routing permissions remain valid. A routing-only row
-- inherits visibility when visibility_override IS NULL.
ALTER TYPE location_visibility ADD VALUE IF NOT EXISTS 'exact';
ALTER TABLE group_location_privacy_overrides
  ALTER COLUMN visibility_override DROP NOT NULL;

-- The new registration gate applies to future signups. Existing accounts may
-- have chosen not to store a personal location, or already deleted their last one.
UPDATE users
SET location_onboarding_completed = true
WHERE status = 'active' AND NOT location_onboarding_completed;

-- Store one default in the existing ownership-checked relation. Preserve
-- existing personal defaults and use oldest creation time, then ID, for fallback.
INSERT INTO default_starting_locations (user_id, saved_location_id)
SELECT DISTINCT ON (user_id) user_id, id
FROM saved_locations
ORDER BY user_id, created_at, id
ON CONFLICT (user_id) DO UPDATE
  SET saved_location_id = EXCLUDED.saved_location_id, saved_place_id = NULL
  WHERE default_starting_locations.saved_location_id IS NULL;

CREATE FUNCTION v2_set_first_personal_default() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO default_starting_locations (user_id, saved_location_id)
  VALUES (NEW.user_id, NEW.id)
  ON CONFLICT (user_id) DO UPDATE
    SET saved_location_id = EXCLUDED.saved_location_id, saved_place_id = NULL
    WHERE default_starting_locations.saved_location_id IS NULL;
  UPDATE users SET location_onboarding_completed = true
  WHERE id = NEW.user_id AND NOT location_onboarding_completed;
  RETURN NULL;
END $$;

CREATE TRIGGER set_first_personal_default AFTER INSERT ON saved_locations FOR EACH ROW
  EXECUTE FUNCTION v2_set_first_personal_default();

CREATE FUNCTION v2_require_personal_default() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE owner_id text;
BEGIN
  FOR owner_id IN
    SELECT DISTINCT affected.owner_id FROM unnest(
      CASE TG_OP
        WHEN 'INSERT' THEN ARRAY[NEW.user_id]
        WHEN 'DELETE' THEN ARRAY[OLD.user_id]
        ELSE ARRAY[OLD.user_id, NEW.user_id]
      END
    ) AS affected(owner_id)
  LOOP
    IF EXISTS (SELECT FROM saved_locations WHERE user_id = owner_id)
      AND NOT EXISTS (
        SELECT FROM default_starting_locations WHERE user_id = owner_id AND saved_location_id IS NOT NULL
      )
    THEN
      RAISE EXCEPTION 'A user with saved personal locations requires a personal default' USING ERRCODE='23514';
    END IF;
  END LOOP;
  RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER personal_default_on_selection
  AFTER INSERT OR UPDATE OR DELETE ON default_starting_locations
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION v2_require_personal_default();

CREATE CONSTRAINT TRIGGER personal_default_on_owner_change
  AFTER UPDATE OF user_id ON saved_locations
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION v2_require_personal_default();

CREATE FUNCTION v2_touch_default_preference() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  UPDATE users SET updated_at = statement_timestamp()
  WHERE id = COALESCE(NEW.user_id, OLD.user_id) AND status = 'active';
  RETURN NULL;
END $$;

CREATE TRIGGER touch_default_preference AFTER INSERT OR UPDATE OR DELETE ON default_starting_locations FOR EACH ROW
  EXECUTE FUNCTION v2_touch_default_preference();

-- Visibility does not authorize internal routing. Route with current explicit
-- context consent or current automatic consent, honoring existing restrictions.
CREATE OR REPLACE FUNCTION v2_routing_allowed(participant uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT coalesce((SELECT p.participation_status='accepted' AND p.location_status='available'
  AND s.status='active' AND s.expires_at>statement_timestamp()
  AND CASE WHEN p.participant_type='manual' THEN p.manual_latitude IS NOT NULL AND p.location_expires_at>statement_timestamp()
  ELSE v2_session_access(s.id,p.user_id) AND gp.routing_usage_override IS DISTINCT FROM false
   AND CASE WHEN ov.consent_policy_version IS NOT NULL THEN
     ov.consent_policy_version='private-routing-v1'
     AND (ov.source_type<>'default_location' OR d.user_id IS NOT NULL)
   ELSE d.user_id IS NOT NULL AND pr.automatic_routing_usage
     AND pr.consent_policy_version='smart-meetup-location-v1' AND pr.consent_at<=statement_timestamp()
     AND sl.privacy_mode IS DISTINCT FROM 'private'
     AND slgp.privacy_mode IS DISTINCT FROM 'private'
   END END
 FROM meetup_participants p JOIN meetup_sessions s ON s.id=p.meetup_session_id
 LEFT JOIN user_location_privacy pr ON pr.user_id=p.user_id
 LEFT JOIN group_location_privacy_overrides gp ON gp.group_id=s.group_id AND gp.user_id=p.user_id
 LEFT JOIN default_starting_locations d ON d.user_id=p.user_id
 LEFT JOIN saved_locations sl ON sl.user_id=d.user_id AND sl.id=d.saved_location_id
 LEFT JOIN saved_location_group_permissions slgp ON slgp.saved_location_id=sl.id AND slgp.group_id=s.group_id
 LEFT JOIN LATERAL (
   SELECT candidate.id, candidate.consent_policy_version, candidate.source_type
   FROM starting_location_overrides candidate
   WHERE candidate.user_id=p.user_id AND candidate.expires_at>statement_timestamp()
     AND candidate.consent_policy_version IN ('starting-location-context-v1','private-routing-v1')
     AND (candidate.meetup_session_id=s.id OR (candidate.meetup_session_id IS NULL AND candidate.outing_id=s.outing_id))
   ORDER BY (candidate.meetup_session_id IS NOT NULL) DESC
   LIMIT 1
 ) ov ON true
 WHERE p.id=participant), false)
$$;
