BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE support_feedback (
  reference uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id varchar(128) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  request_id uuid NOT NULL,
  category varchar(24) NOT NULL CHECK(category IN ('bug','feature','general','account','privacy')),
  description text NOT NULL CHECK(length(trim(description)) BETWEEN 10 AND 2000),
  diagnostics jsonb,
  screenshot bytea CHECK(octet_length(screenshot)<=131072),
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  UNIQUE(user_id,request_id)
);
CREATE INDEX support_feedback_queue ON support_feedback(reviewed_at,created_at);
REVOKE ALL ON support_feedback FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles WHERE rolname='yalla_app') THEN
    REVOKE ALL ON support_feedback FROM yalla_app;
    GRANT INSERT, DELETE, SELECT ON support_feedback TO yalla_app;
  END IF;
END $$;
-- Covers account tombstoning even while the previous API is still serving.
CREATE FUNCTION clear_deleted_feedback() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  DELETE FROM support_feedback WHERE user_id=NEW.id;
  RETURN NEW;
END $$;
CREATE TRIGGER clear_deleted_feedback AFTER UPDATE OF status ON users
  FOR EACH ROW WHEN (NEW.status IN ('deletion_pending','deleted')) EXECUTE FUNCTION clear_deleted_feedback();
COMMIT;
