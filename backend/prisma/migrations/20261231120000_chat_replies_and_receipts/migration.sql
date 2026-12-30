ALTER TABLE "chat_messages"
  ADD COLUMN "reply_to_message_id" UUID;

ALTER TABLE "chat_messages"
  ADD CONSTRAINT "chat_messages_reply_to_fkey"
    FOREIGN KEY ("reply_to_message_id")
    REFERENCES "chat_messages"("id")
    ON DELETE SET NULL ON UPDATE NO ACTION;

CREATE INDEX "chat_messages_outing_id_reply_to_message_id_idx"
  ON "chat_messages"("outing_id", "reply_to_message_id");

CREATE TABLE "chat_message_receipts" (
  "message_id" UUID NOT NULL,
  "outing_id" UUID NOT NULL,
  "recipient_id" VARCHAR(128) NOT NULL,
  "delivered_at" TIMESTAMPTZ(6),
  "read_at" TIMESTAMPTZ(6),
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "chat_message_receipts_pkey" PRIMARY KEY ("message_id", "recipient_id"),
  CONSTRAINT "chat_message_receipts_read_after_delivered_check"
    CHECK ("read_at" IS NULL OR "delivered_at" IS NOT NULL),
  CONSTRAINT "chat_message_receipts_message_fkey"
    FOREIGN KEY ("outing_id", "message_id")
    REFERENCES "chat_messages"("outing_id", "id")
    ON DELETE CASCADE ON UPDATE NO ACTION,
  CONSTRAINT "chat_message_receipts_recipient_fkey"
    FOREIGN KEY ("outing_id", "recipient_id")
    REFERENCES "outing_participants"("outing_id", "user_id")
    ON DELETE CASCADE ON UPDATE NO ACTION
);

CREATE INDEX "chat_message_receipts_outing_recipient_delivered_idx"
  ON "chat_message_receipts"("outing_id", "recipient_id", "delivered_at");

CREATE INDEX "chat_message_receipts_outing_recipient_read_idx"
  ON "chat_message_receipts"("outing_id", "recipient_id", "read_at");

CREATE INDEX "chat_message_receipts_outing_message_idx"
  ON "chat_message_receipts"("outing_id", "message_id");

CREATE OR REPLACE FUNCTION v2_check_outing_activity() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE person text; erasing text; mention_pattern text; outing outings%ROWTYPE; round outing_voting_rounds%ROWTYPE;
BEGIN
 IF TG_TABLE_NAME='chat_messages' THEN person:=NEW.sender_id; ELSE person:=NEW.user_id; END IF;
 -- Account erasure can redact a historical message without reopening chat.
 -- Ordinary message mutations still go through the current participation and cutoff checks.
 IF TG_TABLE_NAME='chat_messages' AND TG_OP='UPDATE' THEN
   IF OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL AND NEW.text IS NULL
     AND NEW.edited_at IS NOT DISTINCT FROM OLD.edited_at
     AND EXISTS (SELECT FROM users u JOIN account_deletions d ON d.firebase_uid=u.id
                 WHERE u.id=person AND u.status='deletion_pending' AND d.completed_at IS NULL) THEN
     NEW.audio_media_id:=NULL;
     NEW.audio_duration_ms:=NULL;
     NEW.audio_waveform:=NULL;
     NEW.deleted_at:=statement_timestamp();
     RETURN NEW;
   END IF;
   -- Permit only the exact structured mention substitution during the
   -- same transaction that erased the mentioned account.
   erasing:=current_setting('yalla.account_erasure_subject', true);
   IF erasing IS NOT NULL AND OLD.deleted_at IS NULL
      AND EXISTS (SELECT FROM users u JOIN account_deletions d ON d.user_id=u.id
                  WHERE u.id=erasing AND u.status='deletion_pending' AND d.database_deleted_at IS NULL) THEN
     mention_pattern:=v2_chat_account_mention_pattern(erasing);
     IF NEW.text IS DISTINCT FROM OLD.text AND NEW.text=regexp_replace(OLD.text,mention_pattern,'Deleted account','g')
        AND to_jsonb(NEW)-ARRAY['text','updated_at']=to_jsonb(OLD)-ARRAY['text','updated_at'] THEN
       RETURN NEW;
     END IF;
   END IF;
 END IF;
 IF TG_TABLE_NAME='departure_reminders' THEN
  IF NEW.status IN ('cancelled','stale','failed','skipped') THEN RETURN NEW; END IF;
 END IF;
 PERFORM 1 FROM users WHERE id=person AND status='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'An active account is required' USING ERRCODE='23514'; END IF;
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
   IF NEW.deleted_at IS NOT NULL THEN
     NEW.text:=NULL;
     NEW.audio_media_id:=NULL;
     NEW.audio_duration_ms:=NULL;
     NEW.audio_waveform:=NULL;
     NEW.deleted_at:=statement_timestamp();
   ELSIF NEW.text IS DISTINCT FROM OLD.text THEN NEW.edited_at:=statement_timestamp(); END IF;
  END IF;
  IF NEW.deleted_at IS NULL THEN
    IF NEW.message_type = 'voice' THEN
      IF NEW.audio_media_id IS NULL THEN
        RAISE EXCEPTION 'Voice message requires audio media' USING ERRCODE='23514';
      END IF;
    ELSIF nullif(btrim(NEW.text),'') IS NULL THEN
      RAISE EXCEPTION 'Message has no text' USING ERRCODE='23514';
    END IF;
  END IF;
 ELSIF TG_TABLE_NAME='outing_attendance' THEN
  IF person=outing.created_by AND NEW.status<>'going' THEN RAISE EXCEPTION 'Outing creator attendance must be going' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN NEW;
END $$;
