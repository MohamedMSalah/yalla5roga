BEGIN;

-- Remove an ineligible voter's selections while the current round is open.
-- Once the deadline has passed, the close routine uses the preserved ballot.
CREATE FUNCTION v2_prune_open_ballots_on_revocation() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE person text; affected_outing uuid; candidate_round record;
BEGIN
 IF TG_TABLE_NAME='users' THEN
  person:=NEW.id;
 ELSE
  person:=NEW.user_id;
  affected_outing:=NEW.outing_id;
 END IF;

 FOR candidate_round IN
  SELECT r.outing_id,r.round_number,r.ends_at
  FROM outing_voting_rounds r
  JOIN outings o ON o.id=r.outing_id AND o.current_round_number=r.round_number
  WHERE o.status='voting' AND r.status='active' AND r.ends_at>clock_timestamp()
    AND (affected_outing IS NULL OR affected_outing=o.id)
    AND EXISTS (
      SELECT FROM outing_votes v
      WHERE v.outing_id=r.outing_id AND v.round_number=r.round_number AND v.user_id=person
    )
  ORDER BY r.outing_id
  FOR UPDATE OF r
 LOOP
  IF candidate_round.ends_at<=clock_timestamp() THEN CONTINUE; END IF;
  BEGIN
   DELETE FROM outing_votes
   WHERE outing_id=candidate_round.outing_id AND round_number=candidate_round.round_number AND user_id=person;
  EXCEPTION WHEN check_violation THEN
   -- The ordinary ballot trigger rejects deletion after the cutoff.
   -- Let membership revocation finish and keep this ballot if the cutoff
   -- passed during the delete. Propagate any checks before the cutoff.
   IF candidate_round.ends_at>clock_timestamp() THEN RAISE; END IF;
  END;
 END LOOP;
 RETURN NULL;
END $$;

CREATE TRIGGER prune_ballots_on_participant_revocation
 AFTER UPDATE OF status ON outing_participants FOR EACH ROW
 WHEN (OLD.status='accepted' AND NEW.status<>'accepted')
 EXECUTE FUNCTION v2_prune_open_ballots_on_revocation();

CREATE TRIGGER prune_ballots_on_account_revocation
 AFTER UPDATE OF status ON users FOR EACH ROW
 WHEN (OLD.status='active' AND NEW.status<>'active')
 EXECUTE FUNCTION v2_prune_open_ballots_on_revocation();

COMMIT;
