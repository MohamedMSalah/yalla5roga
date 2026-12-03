BEGIN;

CREATE OR REPLACE FUNCTION v2_invitation_acceptance() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE decided_at timestamptz;
BEGIN
 IF NEW.status='accepted' AND (TG_OP='INSERT' OR OLD.status IS DISTINCT FROM NEW.status) THEN
  decided_at:=clock_timestamp();
  IF NEW.invitee_user_id IS NULL OR NEW.expires_at<=decided_at OR NOT EXISTS
    (SELECT FROM users WHERE id=NEW.invitee_user_id AND phone=NEW.invited_phone AND status='active' FOR SHARE) THEN
   RAISE EXCEPTION 'Invitation acceptance requires an active matching account before expiry' USING ERRCODE='23514';
  END IF;
  INSERT INTO group_members(group_id,user_id,joined_at)
    VALUES(NEW.group_id,NEW.invitee_user_id,decided_at) ON CONFLICT DO NOTHING;
  NEW.resolved_at:=greatest(NEW.created_at,decided_at);
 END IF;
 RETURN NEW;
END $$;

COMMIT;
