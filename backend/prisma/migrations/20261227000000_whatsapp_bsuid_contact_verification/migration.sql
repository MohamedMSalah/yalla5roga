BEGIN;

ALTER TABLE whatsapp_challenges
  DROP CONSTRAINT IF EXISTS whatsapp_challenges_state_check;

ALTER TABLE whatsapp_challenges
  ADD CONSTRAINT whatsapp_challenges_state_check
  CHECK (state IN (
    'PENDING',
    'WAITING_FOR_CONTACT_SHARE',
    'CONTACT_RECEIVED',
    'PHONE_MISMATCH',
    'VERIFIED',
    'CONSUMED',
    'EXPIRED',
    'CANCELLED',
    'FAILED'
  ));

ALTER TABLE whatsapp_challenges
  ADD COLUMN IF NOT EXISTS language varchar(5) NOT NULL DEFAULT 'en'
    CHECK (language IN ('en', 'ar')),
  ADD COLUMN IF NOT EXISTS sender_identity_type text
    CHECK (sender_identity_type IS NULL OR sender_identity_type IN ('phone', 'bsuid', 'both')),
  ADD COLUMN IF NOT EXISTS sender_bsuid_hash text,
  ADD COLUMN IF NOT EXISTS contact_request_status text NOT NULL DEFAULT 'NONE'
    CHECK (contact_request_status IN (
      'NONE',
      'PENDING',
      'SENT',
      'ACCEPTED',
      'RECEIVED',
      'COMPLETED',
      'UNAVAILABLE',
      'FAILED'
    )),
  ADD COLUMN IF NOT EXISTS contact_request_message_id_hash text,
  ADD COLUMN IF NOT EXISTS contact_sharing_origin text,
  ADD COLUMN IF NOT EXISTS verified_message_id_hash text,
  ADD COLUMN IF NOT EXISTS failure_reason text
    CHECK (failure_reason IS NULL OR failure_reason IN (
      'PHONE_MISMATCH',
      'INVALID_CONTACT',
      'MAX_ATTEMPTS',
      'CONTACT_UNSUPPORTED',
      'EXPIRED',
      'CANCELLED'
    )),
  ADD COLUMN IF NOT EXISTS contact_requested_at timestamptz,
  ADD COLUMN IF NOT EXISTS contact_received_at timestamptz,
  ADD COLUMN IF NOT EXISTS failed_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS consumed_at timestamptz,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

CREATE INDEX IF NOT EXISTS whatsapp_challenges_bsuid_active_idx
  ON whatsapp_challenges (sender_bsuid_hash, updated_at DESC)
  WHERE sender_bsuid_hash IS NOT NULL
    AND state IN ('PENDING', 'WAITING_FOR_CONTACT_SHARE', 'CONTACT_RECEIVED', 'PHONE_MISMATCH');

CREATE INDEX IF NOT EXISTS whatsapp_challenges_contact_req_msg_idx
  ON whatsapp_challenges (contact_request_message_id_hash)
  WHERE contact_request_message_id_hash IS NOT NULL;

COMMIT;
