BEGIN;

-- Keep existing routed calculations and personal transportation preferences.
-- Geographic recommendations have no persisted travel estimates.
CREATE OR REPLACE FUNCTION v2_check_recommendation_tallies() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE rid uuid; bad boolean; calc uuid;
BEGIN
 IF TG_TABLE_NAME='meetup_calculations' THEN calc:=NEW.id;
 ELSIF TG_TABLE_NAME='meetup_recommendations' THEN rid:=NEW.id;
 ELSE rid:=CASE WHEN TG_OP='DELETE' THEN OLD.recommendation_id ELSE NEW.recommendation_id END; END IF;
 SELECT EXISTS (SELECT FROM meetup_recommendations r JOIN meetup_calculations c ON c.id=r.calculation_id
  LEFT JOIN LATERAL (SELECT count(*) n,sum(duration_seconds) duration,min(duration_seconds) shortest,max(duration_seconds) longest,
   avg(duration_seconds) mean,sum(distance_meters) distance FROM meetup_travel_estimates e WHERE e.recommendation_id=r.id AND route_status='available') t ON true
  WHERE c.status IN ('ready','partial') AND (c.id=calc OR r.id=rid) AND (
    (c.optimization_policy_version='5' AND (t.n<>0 OR r.total_duration_seconds<>0 OR r.total_distance_meters<>0))
    OR (c.optimization_policy_version<>'5' AND (t.n=0 OR t.duration<>r.total_duration_seconds
   OR t.shortest<>r.minimum_duration_seconds OR t.longest<>r.maximum_duration_seconds OR abs(t.mean-r.average_duration_seconds)>0.500001
   OR abs(t.distance-r.total_distance_meters)>0.500001)))) INTO bad;
 IF bad THEN RAISE EXCEPTION 'Ready recommendation totals differ from available participant estimates' USING ERRCODE='23514'; END IF;
 RETURN NULL;
END $$;
CREATE OR REPLACE FUNCTION v2_input_change() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE row_data jsonb; person text; session_id uuid; outing uuid; grp uuid; mode_only boolean := false;
BEGIN
 row_data:=CASE WHEN TG_OP='DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END;
 person:=row_data->>'user_id'; session_id:=(row_data->>'meetup_session_id')::uuid; outing:=(row_data->>'outing_id')::uuid; grp:=(row_data->>'group_id')::uuid;
 IF TG_TABLE_NAME='users' THEN person:=NEW.id; END IF;
 -- Mode-only changes still invalidate outing departure reminders, where travel
 -- preferences are used. Geographic Smart Meetup inputs remain current.
 IF TG_OP='UPDATE' THEN
  mode_only:=(TG_TABLE_NAME='users' AND (to_jsonb(OLD)->>'status') IS NOT DISTINCT FROM (row_data->>'status'))
   OR (TG_TABLE_NAME IN ('saved_locations','saved_places') AND
     (to_jsonb(OLD)-'preferred_transport_mode'-'updated_at')=(row_data-'preferred_transport_mode'-'updated_at'))
   OR (TG_TABLE_NAME='starting_location_overrides' AND
     (to_jsonb(OLD)-'transport_mode'-'updated_at')=(row_data-'transport_mode'-'updated_at'));
 ELSIF TG_TABLE_NAME='starting_location_overrides' THEN
  mode_only:=coalesce(row_data->>'source_type'='default_location' AND row_data->>'consent_policy_version' IS NULL
    AND row_data->>'transport_mode' IS NOT NULL, false);
 END IF;
 IF TG_TABLE_NAME='outings' THEN outing:=NEW.id; grp:=NULL; END IF;
 IF TG_TABLE_NAME='group_members' AND TG_OP='DELETE' THEN
  UPDATE outing_participants p SET status='revoked' FROM outings o WHERE p.outing_id=o.id AND o.group_id=grp AND p.user_id=person
   AND p.participation_source='group_membership' AND p.status IN ('pending','accepted');
  UPDATE meetup_participants p SET participation_status='removed',location_status='unavailable' FROM meetup_sessions s
   WHERE s.id=p.meetup_session_id AND s.group_id=grp AND p.user_id=person AND p.participation_status IN ('pending','accepted');
 END IF;
 IF session_id IS NOT NULL THEN
  UPDATE meetup_sessions SET input_version=input_version+1,input_fingerprint=NULL WHERE id=session_id AND status='active'
   AND (NOT mode_only OR coalesce(left(input_fingerprint,4),'')<>'geo5');
 ELSIF outing IS NOT NULL THEN
  UPDATE meetup_sessions SET input_version=input_version+1,input_fingerprint=NULL WHERE outing_id=outing AND status='active'
   AND (NOT mode_only OR coalesce(left(input_fingerprint,4),'')<>'geo5');
 ELSIF person IS NOT NULL THEN
  UPDATE meetup_sessions s SET input_version=input_version+1,input_fingerprint=NULL WHERE s.status='active'
   AND (NOT mode_only OR coalesce(left(s.input_fingerprint,4),'')<>'geo5') AND (grp IS NULL OR s.group_id=grp)
   AND (s.created_by_user_id=person OR EXISTS(SELECT FROM meetup_participants p WHERE p.meetup_session_id=s.id AND p.user_id=person));
 END IF;
 IF session_id IS NULL AND (outing IS NOT NULL OR person IS NOT NULL) THEN PERFORM v2_stale_reminders(person,outing); END IF;
 RETURN NULL;
END $$;

COMMIT;
