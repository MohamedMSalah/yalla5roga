BEGIN;

-- Keep the outbox check in sync with the existing producers. In the legacy
-- constraint these four supported events rolled back the inbox write as well.
ALTER TABLE notification_events
  DROP CONSTRAINT ck_notification_events_known_event,
  ADD CONSTRAINT ck_notification_events_known_event CHECK (event_type IN (
    'group_created', 'group_updated', 'member_joined', 'member_left', 'member_removed',
    'membership_activated', 'outing_created', 'outing_reminder', 'voting_started',
    'voting_deadline_approaching', 'voting_closed', 'voting_deadline_updated', 'rsvp_opened',
    'venue_reminder', 'arrival_reminder', 'arrival_changed', 'chat_updated', 'chat_deleted',
    'conversation_read', 'invitation_resolved', 'group_invite', 'outing_invite', 'outing_updated',
    'attendance_changed', 'chat_message', 'voting_closed_early', 'voting_deadline_reached',
    'winner_selected', 'tie_break_selected', 'outing_confirmed', 'outing_cancelled',
    'smart_meetup_changed', 'meetup_location_requested', 'departure_reminder', 'password_changed', 'system'
  ));

-- Keep inbox writes out of the initialization window. Backfill each account
-- independently so cursor zero works for both upgraded and new installations.
ALTER TABLE notifications ADD COLUMN updated_at timestamptz(6) NOT NULL DEFAULT now();
UPDATE notifications
SET updated_at = greatest(created_at, coalesce(read_at, created_at));

CREATE TABLE notification_sync_heads (
  user_id varchar(128) PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE ON UPDATE NO ACTION,
  cursor bigint NOT NULL
);

CREATE TABLE notification_sync_changes (
  user_id varchar(128) NOT NULL REFERENCES users(id) ON DELETE CASCADE ON UPDATE NO ACTION,
  cursor bigint NOT NULL,
  notification_id uuid NOT NULL,
  kind varchar(7) NOT NULL CHECK (kind IN ('new', 'updated', 'deleted')),
  transaction_id bigint,
  PRIMARY KEY (user_id, cursor)
);

CREATE INDEX notification_sync_changes_notification_idx
  ON notification_sync_changes (user_id, notification_id, cursor);
CREATE INDEX notification_sync_changes_transaction_idx
  ON notification_sync_changes (transaction_id, user_id, cursor);

INSERT INTO notification_sync_changes (user_id, cursor, notification_id, kind)
SELECT user_id, row_number() OVER (PARTITION BY user_id ORDER BY created_at, id), id, 'new'
FROM notifications;

INSERT INTO notification_sync_heads (user_id, cursor)
SELECT user_id, max(cursor) FROM notification_sync_changes GROUP BY user_id;

CREATE FUNCTION set_notification_inbox_updated_at() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.updated_at := greatest(NEW.created_at, coalesce(NEW.read_at, NEW.created_at));
  ELSIF OLD IS DISTINCT FROM NEW THEN
    IF OLD.user_id IS DISTINCT FROM NEW.user_id OR OLD.id IS DISTINCT FROM NEW.id THEN
      RAISE EXCEPTION 'Notification identity is immutable' USING ERRCODE = '23514';
    END IF;
    NEW.updated_at := greatest(clock_timestamp(), OLD.updated_at + interval '1 microsecond');
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER notification_inbox_updated_at
BEFORE INSERT OR UPDATE ON notifications
FOR EACH ROW EXECUTE FUNCTION set_notification_inbox_updated_at();

CREATE FUNCTION record_notification_inbox_changes() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
  recipient record;
  owners varchar(128)[];
  ids uuid[];
  operation varchar(7);
  txid bigint := pg_current_xact_id()::text::bigint;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    operation := 'updated';
    SELECT array_agg(n.user_id ORDER BY n.id), array_agg(n.id ORDER BY n.id)
      INTO owners, ids
      FROM notification_rows n JOIN prior_notification_rows prior ON prior.id = n.id
      WHERE n IS DISTINCT FROM prior;
  ELSE
    operation := CASE WHEN TG_OP = 'INSERT' THEN 'new' ELSE 'deleted' END;
    SELECT array_agg(n.user_id ORDER BY n.id), array_agg(n.id ORDER BY n.id)
      INTO owners, ids FROM notification_rows n;
  END IF;

  FOR recipient IN
    WITH changes AS (
      SELECT c.user_id, c.notification_id,
        row_number() OVER (PARTITION BY c.user_id ORDER BY c.notification_id) AS offset_in_account
      FROM unnest(owners, ids) AS c(user_id, notification_id)
      JOIN users u ON u.id = c.user_id
    ), counts AS (
      SELECT user_id, count(*) AS amount FROM changes GROUP BY user_id
    ), heads AS (
      -- Ordered locks prevent opposing fan-out statements taking account locks
      -- in reverse order. The cursor advances atomically with each account write.
      INSERT INTO notification_sync_heads AS head (user_id, cursor)
      SELECT user_id, amount FROM counts ORDER BY user_id
      ON CONFLICT (user_id) DO UPDATE SET cursor = head.cursor + excluded.cursor
      RETURNING user_id, cursor
    ), journaled AS (
      INSERT INTO notification_sync_changes (user_id, cursor, notification_id, kind, transaction_id)
      SELECT c.user_id, h.cursor - counts.amount + c.offset_in_account,
        c.notification_id, operation, txid
      FROM changes c JOIN counts USING (user_id) JOIN heads h USING (user_id)
      RETURNING user_id
    )
    SELECT DISTINCT user_id FROM journaled
  LOOP
    -- One post-commit wakeup per account and transaction. The payload contains
    -- no notification content. The durable journal retains IDs and tombstones.
    PERFORM pg_notify('notification_inbox_changed', json_build_array(recipient.user_id, txid::text)::text);
  END LOOP;
  RETURN NULL;
END;
$$;

CREATE TRIGGER notification_inbox_inserted AFTER INSERT ON notifications
REFERENCING NEW TABLE AS notification_rows FOR EACH STATEMENT
EXECUTE FUNCTION record_notification_inbox_changes();

CREATE TRIGGER notification_inbox_updated AFTER UPDATE ON notifications
REFERENCING OLD TABLE AS prior_notification_rows NEW TABLE AS notification_rows FOR EACH STATEMENT
EXECUTE FUNCTION record_notification_inbox_changes();

CREATE TRIGGER notification_inbox_deleted AFTER DELETE ON notifications
REFERENCING OLD TABLE AS notification_rows FOR EACH STATEMENT
EXECUTE FUNCTION record_notification_inbox_changes();

COMMIT;
