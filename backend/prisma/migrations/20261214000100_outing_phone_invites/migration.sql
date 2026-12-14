BEGIN;
CREATE TABLE outing_phone_invitations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  outing_id uuid NOT NULL REFERENCES outings(id) ON DELETE CASCADE,
  phone varchar(16) NOT NULL CHECK(phone ~ '^\+[1-9][0-9]{6,14}$'),
  expires_at timestamptz NOT NULL,
  UNIQUE(outing_id,phone)
);
CREATE INDEX outing_phone_invitations_phone_expires_at_idx ON outing_phone_invitations(phone,expires_at);
CREATE INDEX outing_phone_invitations_expires_at_idx ON outing_phone_invitations(expires_at);
COMMIT;
