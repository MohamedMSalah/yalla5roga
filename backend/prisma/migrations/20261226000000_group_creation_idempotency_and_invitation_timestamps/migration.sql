BEGIN;

-- Idempotent group creation key scoped per owner.
ALTER TABLE groups
  ADD COLUMN IF NOT EXISTS create_request_key VARCHAR(128);

CREATE UNIQUE INDEX IF NOT EXISTS groups_owner_create_request_key_idx
  ON groups (owner_id, create_request_key)
  WHERE create_request_key IS NOT NULL;

-- Explicit lifecycle timestamps for group invitations (kept in sync with resolved_at).
ALTER TABLE group_invitations
  ADD COLUMN IF NOT EXISTS accepted_at TIMESTAMPTZ(6),
  ADD COLUMN IF NOT EXISTS declined_at TIMESTAMPTZ(6),
  ADD COLUMN IF NOT EXISTS revoked_at TIMESTAMPTZ(6);

UPDATE group_invitations
  SET accepted_at = COALESCE(resolved_at, updated_at)
  WHERE status = 'accepted' AND accepted_at IS NULL;

UPDATE group_invitations
  SET declined_at = COALESCE(resolved_at, updated_at)
  WHERE status = 'declined' AND declined_at IS NULL;

UPDATE group_invitations
  SET revoked_at = COALESCE(resolved_at, updated_at)
  WHERE status = 'revoked' AND revoked_at IS NULL;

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
  NEW.accepted_at:=COALESCE(NEW.accepted_at,NEW.resolved_at);
 END IF;
 RETURN NEW;
END $$;

COMMIT;
