BEGIN;

ALTER TABLE outing_participants ADD COLUMN outing_seen_at timestamptz(6);

CREATE TABLE outing_voting_views (
  outing_id uuid NOT NULL,
  round_number integer NOT NULL,
  user_id varchar(128) NOT NULL,
  seen_at timestamptz(6) NOT NULL DEFAULT now(),
  PRIMARY KEY (outing_id, round_number, user_id),
  CONSTRAINT outing_voting_views_participant_fkey FOREIGN KEY (outing_id, user_id)
    REFERENCES outing_participants (outing_id, user_id) ON DELETE CASCADE ON UPDATE NO ACTION,
  CONSTRAINT outing_voting_views_round_fkey FOREIGN KEY (outing_id, round_number)
    REFERENCES outing_voting_rounds (outing_id, round_number) ON DELETE CASCADE ON UPDATE NO ACTION
);

CREATE INDEX outing_voting_views_outing_id_user_id_idx ON outing_voting_views (outing_id, user_id);
CREATE INDEX chat_messages_activity_idx ON chat_messages (outing_id, sent_at DESC, id DESC)
  INCLUDE (sender_id) WHERE deleted_at IS NULL;

COMMIT;
