BEGIN;
SET LOCAL lock_timeout = '5s';
DROP TRIGGER account_inputs ON users;
ALTER TABLE users DROP CONSTRAINT ck_users_deleted_state, DROP COLUMN default_transport_mode;
ALTER TABLE users
  ADD CONSTRAINT ck_users_deleted_state CHECK (
    (status = 'deleted' AND deleted_at IS NOT NULL AND deleted_at >= created_at
      AND phone IS NULL AND name = 'Deleted account' AND password_hash IS NULL
      AND profile_media_id IS NULL AND default_country_id IS NULL
      AND preferred_language = 'en'
      AND NOT location_onboarding_completed)
    OR (status <> 'deleted' AND deleted_at IS NULL)
  );

ALTER TABLE saved_locations DROP COLUMN preferred_transport_mode;
ALTER TABLE saved_places DROP COLUMN preferred_transport_mode;
ALTER TABLE starting_location_overrides DROP COLUMN transport_mode;
ALTER TABLE meetup_participants DROP COLUMN transport_mode;
CREATE TRIGGER account_inputs AFTER UPDATE OF status ON users FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE OR REPLACE FUNCTION v2_input_change() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE row_data jsonb; person text; session_id uuid; outing uuid; grp uuid;
BEGIN
 row_data:=CASE WHEN TG_OP='DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END;
 person:=row_data->>'user_id'; session_id:=(row_data->>'meetup_session_id')::uuid; outing:=(row_data->>'outing_id')::uuid; grp:=(row_data->>'group_id')::uuid;
 IF TG_TABLE_NAME='users' THEN person:=NEW.id; END IF;
 IF TG_TABLE_NAME='outings' THEN outing:=NEW.id; grp:=NULL; END IF;
 IF TG_TABLE_NAME='group_members' AND TG_OP='DELETE' THEN
  UPDATE outing_participants p SET status='revoked' FROM outings o WHERE p.outing_id=o.id AND o.group_id=grp AND p.user_id=person
   AND p.participation_source='group_membership' AND p.status IN ('pending','accepted');
  UPDATE meetup_participants p SET participation_status='removed',location_status='unavailable' FROM meetup_sessions s
   WHERE s.id=p.meetup_session_id AND s.group_id=grp AND p.user_id=person AND p.participation_status IN ('pending','accepted');
 END IF;
 IF session_id IS NOT NULL THEN
  UPDATE meetup_sessions SET input_version=input_version+1,input_fingerprint=NULL WHERE id=session_id AND status='active'
  ;
 ELSIF outing IS NOT NULL THEN
  UPDATE meetup_sessions SET input_version=input_version+1,input_fingerprint=NULL WHERE outing_id=outing AND status='active'
  ;
 ELSIF person IS NOT NULL THEN
  UPDATE meetup_sessions s SET input_version=input_version+1,input_fingerprint=NULL WHERE s.status='active'
   AND (grp IS NULL OR s.group_id=grp)
   AND (s.created_by_user_id=person OR EXISTS(SELECT FROM meetup_participants p WHERE p.meetup_session_id=s.id AND p.user_id=person));
 END IF;
 IF session_id IS NULL AND (outing IS NOT NULL OR person IS NOT NULL) THEN PERFORM v2_stale_reminders(person,outing); END IF;
 RETURN NULL;
END $$;

COMMIT;
