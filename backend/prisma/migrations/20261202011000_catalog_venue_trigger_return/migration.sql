-- The venue trigger must pass its row through because it runs BEFORE writes.
CREATE OR REPLACE FUNCTION v2_invalidate_venue_inputs() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE venue uuid; owner_id text;
BEGIN
 IF TG_TABLE_NAME='places' THEN venue:=OLD.id;
 ELSE venue:=CASE WHEN TG_OP='DELETE' THEN OLD.place_id ELSE NEW.place_id END; END IF;
 PERFORM v2_invalidate_catalog_place(venue);
 IF TG_TABLE_NAME='places' THEN
  FOR owner_id IN SELECT user_id FROM saved_places WHERE place_id=venue LOOP
   UPDATE meetup_sessions s SET input_version=input_version+1,input_fingerprint=NULL WHERE s.status='active' AND EXISTS
    (SELECT FROM meetup_participants p WHERE p.meetup_session_id=s.id AND p.user_id=owner_id);
   PERFORM v2_stale_reminders(owner_id,NULL);
  END LOOP;
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $$;
