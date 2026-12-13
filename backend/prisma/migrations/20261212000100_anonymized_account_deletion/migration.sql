BEGIN;

ALTER TABLE users ALTER COLUMN phone DROP NOT NULL, ADD COLUMN deleted_at timestamptz(6);

ALTER TABLE account_deletions ADD COLUMN user_id varchar(128);
CREATE UNIQUE INDEX account_deletions_user_id_key ON account_deletions(user_id);
ALTER TABLE account_deletions
  ADD CONSTRAINT account_deletions_user_id_fkey FOREIGN KEY (user_id)
  REFERENCES users(id) ON DELETE RESTRICT ON UPDATE NO ACTION;

-- Legacy jobs keep their journal. Hard-deleted legacy accounts have no row
-- to link. Only scrub legacy placeholders whose database erasure is recorded.
UPDATE account_deletions d SET user_id = u.id
FROM users u
WHERE u.status = 'deletion_pending'
  AND d.account_key = encode(sha256(convert_to(u.id, 'UTF8')), 'hex');

UPDATE users u
SET phone = NULL, name = 'Deleted account', password_hash = NULL,
    profile_media_id = NULL, default_country_id = NULL, default_transport_mode = NULL,
    preferred_language = 'en', location_onboarding_completed = false,
    status = CASE WHEN d.completed_at IS NULL THEN 'deletion_pending'::users_status ELSE 'deleted'::users_status END,
    deleted_at = d.completed_at
FROM account_deletions d
WHERE u.id = d.user_id AND d.database_deleted_at IS NOT NULL AND u.status = 'deletion_pending';

ALTER TABLE users
  ADD CONSTRAINT ck_users_active_phone CHECK (status <> 'active' OR phone IS NOT NULL),
  ADD CONSTRAINT ck_users_deleted_state CHECK (
    (status = 'deleted' AND deleted_at IS NOT NULL AND deleted_at >= created_at
      AND phone IS NULL AND name = 'Deleted account' AND password_hash IS NULL
      AND profile_media_id IS NULL AND default_country_id IS NULL
      AND default_transport_mode IS NULL AND preferred_language = 'en'
      AND NOT location_onboarding_completed)
    OR (status <> 'deleted' AND deleted_at IS NULL)
  );

CREATE INDEX account_deletions_pending_requested_idx
  ON account_deletions(requested_at) WHERE completed_at IS NULL;

CREATE FUNCTION v2_protect_erased_account() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.id = OLD.id AND NEW.created_at = OLD.created_at
     AND ((OLD.status = 'deletion_pending' AND NEW.status IN ('deletion_pending', 'deleted'))
       OR (OLD.status = 'deleted' AND NEW.status = 'deleted' AND NEW.deleted_at = OLD.deleted_at)) THEN
    RETURN NEW;
  END IF;
  RAISE EXCEPTION 'Erased account identity is permanent' USING ERRCODE='23514';
END $$;

CREATE TRIGGER protect_erased_account BEFORE UPDATE OR DELETE ON users
FOR EACH ROW WHEN (OLD.status IN ('deletion_pending', 'deleted'))
EXECUTE FUNCTION v2_protect_erased_account();

-- Serialize writes that could otherwise reintroduce private data or make
-- a pending/deleted user a new member. Foreign-key key-share locks alone
-- do not check lifecycle state. Null owner columns support detached assets.
CREATE FUNCTION v2_require_active_account_for_write() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE actor text := to_jsonb(NEW)->>TG_ARGV[0];
BEGIN
  IF actor IS NOT NULL THEN
    PERFORM 1 FROM users WHERE id = actor AND status = 'active' FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'An active account is required' USING ERRCODE='23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;

DO $$
DECLARE target text; owner_column text;
BEGIN
  FOREACH target IN ARRAY ARRAY[
    'password_recoveries', 'user_fcm_tokens', 'user_notification_preferences',
    'saved_places', 'saved_outings', 'saved_locations', 'default_starting_locations',
    'starting_location_overrides', 'user_location_privacy', 'group_location_privacy_overrides',
    'outing_drafts', 'outing_draft_guests', 'place_reviews', 'meetup_participants',
    'group_members', 'outing_voting_views', 'chat_reads'
  ] LOOP
    EXECUTE format('CREATE TRIGGER require_active_account BEFORE INSERT OR UPDATE ON %I
      FOR EACH ROW EXECUTE FUNCTION v2_require_active_account_for_write(%L)', target, 'user_id');
  END LOOP;
  FOR target, owner_column IN VALUES ('media_assets', 'owner_user_id'), ('meetup_sessions', 'created_by_user_id'),
    ('meetup_discovery_searches', 'requester_id'), ('meetup_location_requests', 'requested_by'),
    ('groups', 'owner_id'), ('outings', 'created_by'), ('outing_participants', 'user_id'),
    ('place_review_reports', 'reporter_id'), ('place_review_blocks', 'viewer_id'),
    ('notifications', 'user_id'), ('notification_events', 'recipient_user_id')
  LOOP
    EXECUTE format('CREATE TRIGGER require_active_account BEFORE INSERT OR UPDATE OF %I ON %I
      FOR EACH ROW EXECUTE FUNCTION v2_require_active_account_for_write(%L)', owner_column, target, owner_column);
  END LOOP;
END $$;

-- A phone-only invite also needs to serialize with deletion of the current
-- phone owner. Reject invites made while that phone is reserved for erasure.
CREATE FUNCTION v2_guard_invitation_erasure() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE owner_status users_status;
BEGIN
  PERFORM 1 FROM users WHERE id = NEW.invited_by_user_id AND status = 'active' FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'An active inviter is required' USING ERRCODE='23514';
  END IF;
  SELECT status INTO owner_status FROM users WHERE phone = NEW.invited_phone FOR SHARE;
  IF owner_status = 'deletion_pending' THEN
    RAISE EXCEPTION 'The invitation recipient is unavailable' USING ERRCODE='23514';
  END IF;
  IF NEW.invitee_user_id IS NOT NULL THEN
    PERFORM 1 FROM users WHERE id = NEW.invitee_user_id AND status = 'active' FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'An active invitee is required' USING ERRCODE='23514';
    END IF;
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER guard_invitation_erasure BEFORE INSERT OR UPDATE OF invited_phone, invitee_user_id
ON group_invitations FOR EACH ROW EXECUTE FUNCTION v2_guard_invitation_erasure();

COMMIT;
