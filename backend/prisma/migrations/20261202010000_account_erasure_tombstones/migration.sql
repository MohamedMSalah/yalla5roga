BEGIN;

CREATE OR REPLACE FUNCTION v2_check_outing_activity() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE person text; outing outings%ROWTYPE; round outing_voting_rounds%ROWTYPE;
BEGIN
 IF TG_TABLE_NAME='chat_messages' THEN person:=NEW.sender_id; ELSE person:=NEW.user_id; END IF;
 -- Account erasure can redact a historical message without reopening chat.
 -- Ordinary message mutations still go through the current participation and cutoff checks.
 IF TG_TABLE_NAME='chat_messages' AND TG_OP='UPDATE' THEN
   IF OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL AND NEW.text IS NULL
     AND NEW.edited_at IS NOT DISTINCT FROM OLD.edited_at
     AND EXISTS (SELECT FROM users u JOIN account_deletions d ON d.firebase_uid=u.id
                 WHERE u.id=person AND u.status='deletion_pending' AND d.completed_at IS NULL) THEN
     NEW.deleted_at:=statement_timestamp();
     RETURN NEW;
   END IF;
 END IF;
 IF TG_TABLE_NAME='departure_reminders' THEN
  IF NEW.status IN ('cancelled','stale','failed','skipped') THEN RETURN NEW; END IF;
 END IF;
 SELECT * INTO STRICT outing FROM outings WHERE id=NEW.outing_id FOR SHARE;
 PERFORM 1 FROM outing_participants WHERE outing_id=NEW.outing_id AND user_id=person FOR SHARE;
 IF NOT v2_can_participate(NEW.outing_id,person) THEN RAISE EXCEPTION 'Current accepted participation required' USING ERRCODE='23514'; END IF;
 IF TG_TABLE_NAME='outing_votes' THEN
  SELECT * INTO round FROM outing_voting_rounds WHERE outing_id=NEW.outing_id AND round_number=NEW.round_number FOR SHARE;
  IF outing.status<>'voting' OR outing.current_round_number IS DISTINCT FROM NEW.round_number OR round.status IS DISTINCT FROM 'active'
   OR clock_timestamp()<round.starts_at OR clock_timestamp()>=round.ends_at THEN
   RAISE EXCEPTION 'Ballots require an active current round within its deadline' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='chat_messages' THEN
  IF outing.status NOT IN ('draft','voting','confirmed') OR outing.scheduled_at+interval '2 hours'<=clock_timestamp() THEN
    RAISE EXCEPTION 'Outing chat is closed' USING ERRCODE='23514'; END IF;
  IF TG_OP='INSERT' THEN NEW.sent_at:=statement_timestamp();
  ELSE
   IF OLD.deleted_at IS NOT NULL OR (NEW.deleted_at IS NULL AND NEW.text IS DISTINCT FROM OLD.text AND OLD.sent_at+interval '60 seconds'<=clock_timestamp()) THEN
     RAISE EXCEPTION 'Message is deleted or edit window expired' USING ERRCODE='23514'; END IF;
   IF NEW.deleted_at IS NOT NULL THEN NEW.text:=NULL; NEW.deleted_at:=statement_timestamp();
   ELSIF NEW.text IS DISTINCT FROM OLD.text THEN NEW.edited_at:=statement_timestamp(); END IF;
  END IF;
  IF NEW.deleted_at IS NULL AND nullif(btrim(NEW.text),'') IS NULL THEN RAISE EXCEPTION 'Message has no text' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='outing_attendance' THEN
  IF person=outing.created_by AND NEW.status<>'going' THEN RAISE EXCEPTION 'Outing creator attendance must be going' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN NEW;
END $$;

COMMIT;
