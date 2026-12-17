BEGIN;
SET LOCAL lock_timeout = '3s';

-- Private review evidence only. A decision never changes a public place.
CREATE TABLE place_contributions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  submitted_by varchar(128) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  kind varchar(32) NOT NULL CHECK (kind IN ('new_place','correction','closed','prohibited','duplicate')),
  owner_claim boolean NOT NULL DEFAULT false,
  place_id uuid REFERENCES places(id) ON DELETE RESTRICT,
  duplicate_of uuid REFERENCES places(id) ON DELETE RESTRICT,
  evidence jsonb NOT NULL CHECK (jsonb_typeof(evidence) = 'object'),
  fingerprint varchar(64) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  status varchar(16) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  reviewed_by varchar(128) REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  reason varchar(500),
  CHECK ((kind = 'new_place') = (place_id IS NULL)),
  CHECK ((kind = 'duplicate') = (duplicate_of IS NOT NULL)),
  CHECK (place_id <> duplicate_of),
  CHECK (reviewed_by <> submitted_by),
  CHECK ((status = 'pending' AND reviewed_at IS NULL AND reviewed_by IS NULL AND reason IS NULL)
      OR (status <> 'pending' AND reviewed_at IS NOT NULL AND
          ((reviewed_by IS NULL AND reason IS NULL) OR (reviewed_by IS NOT NULL AND reason IS NOT NULL))))
);
CREATE UNIQUE INDEX place_contributions_pending_idx ON place_contributions(submitted_by,fingerprint)
  WHERE status = 'pending';
CREATE INDEX place_contributions_submitted_by_created_at_idx ON place_contributions(submitted_by,created_at);
CREATE INDEX place_contributions_status_created_at_id_idx ON place_contributions(status,created_at,id);
CREATE INDEX place_contributions_reviewed_by_idx ON place_contributions(reviewed_by);
CREATE INDEX place_contributions_place_id_idx ON place_contributions(place_id);
CREATE INDEX place_contributions_duplicate_of_idx ON place_contributions(duplicate_of);

-- Account deletion retains anonymized users. Erase private input immediately.
CREATE FUNCTION erase_place_contributions() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  DELETE FROM place_contributions WHERE submitted_by = OLD.id;
  UPDATE place_contributions SET reviewed_by = NULL, reason = NULL WHERE reviewed_by = OLD.id;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER erase_place_contributions_on_status BEFORE UPDATE OF status ON users
  FOR EACH ROW WHEN (NEW.status IN ('deletion_pending','deleted')) EXECUTE FUNCTION erase_place_contributions();
CREATE TRIGGER erase_place_contributions_on_delete BEFORE DELETE ON users
  FOR EACH ROW EXECUTE FUNCTION erase_place_contributions();
COMMIT;
