BEGIN;
CREATE TABLE whatsapp_challenges (
 id uuid PRIMARY KEY, code_hash text NOT NULL UNIQUE, session_hash text NOT NULL,
 phone varchar(16) NOT NULL CHECK(phone ~ '^\+[1-9][0-9]{6,14}$'),
 purpose text NOT NULL CHECK(purpose IN ('signup','recovery','change','delete')),
 actor text, state text NOT NULL DEFAULT 'PENDING' CHECK(state IN ('PENDING','VERIFIED','CANCELLED','CONSUMED','FAILED')),
 attempts integer NOT NULL DEFAULT 0 CHECK(attempts>=0),
 created_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz NOT NULL,
 verified_at timestamptz, CHECK ((actor IS NULL) = (purpose IN ('signup','recovery'))),
 CHECK(expires_at>created_at), CHECK(state NOT IN ('VERIFIED','CONSUMED') OR verified_at IS NOT NULL)
);
CREATE INDEX whatsapp_challenges_expires_at_idx ON whatsapp_challenges(expires_at);
CREATE TABLE whatsapp_events (
 event_hash text PRIMARY KEY, received_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX whatsapp_events_received_at_idx ON whatsapp_events(received_at);
CREATE TABLE whatsapp_consent (
 phone_hash text PRIMARY KEY, evidence text, language text NOT NULL DEFAULT 'en',
 valid_until timestamptz NOT NULL, updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE whatsapp_dispatch (
 invitation_id uuid PRIMARY KEY, kind text NOT NULL CHECK(kind IN ('group','outing','special_event')),
 provider_id text UNIQUE, state text NOT NULL DEFAULT 'queued',
 attempts integer NOT NULL DEFAULT 0, next_at timestamptz NOT NULL DEFAULT now(),
 reserved_at timestamptz, estimated_micros integer NOT NULL DEFAULT 0 CHECK(estimated_micros>=0)
);
CREATE INDEX whatsapp_dispatch_state_next_at_idx ON whatsapp_dispatch(state,next_at);
CREATE INDEX whatsapp_dispatch_reserved_at_idx ON whatsapp_dispatch(reserved_at);
COMMIT;
