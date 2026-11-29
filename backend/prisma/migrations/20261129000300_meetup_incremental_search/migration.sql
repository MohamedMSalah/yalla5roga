BEGIN;

CREATE TYPE meetup_discovery_status AS ENUM (
  'RUNNING', 'COMPLETED', 'PARTIAL', 'EXHAUSTED', 'TEMPORARY_ROUTING_FAILURE',
  'FAILED', 'CANCELLED', 'LIMIT_REACHED', 'SUPERSEDED', 'EXPIRED'
);

CREATE TABLE meetup_discovery_searches (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  meetup_session_id UUID NOT NULL REFERENCES meetup_sessions(id) ON DELETE CASCADE ON UPDATE NO ACTION,
  requester_id VARCHAR(128) NOT NULL REFERENCES users(id) ON DELETE CASCADE ON UPDATE NO ACTION,
  start_key VARCHAR(128) NOT NULL,
  start_fingerprint CHAR(64) NOT NULL,
  configuration_fingerprint CHAR(64) NOT NULL,
  preferences JSONB NOT NULL,
  city_ids TEXT[] NOT NULL,
  random_seed UUID NOT NULL,
  scan_after UUID,
  scan_wrapped BOOLEAN NOT NULL DEFAULT false,
  status meetup_discovery_status NOT NULL,
  result_count INTEGER NOT NULL DEFAULT 0 CHECK (result_count BETWEEN 0 AND 50),
  created_at TIMESTAMPTZ(6) NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ(6) NOT NULL,
  superseded_at TIMESTAMPTZ(6),
  CONSTRAINT meetup_discovery_start_key UNIQUE (meetup_session_id, requester_id, start_key)
);

CREATE UNIQUE INDEX meetup_discovery_one_current
  ON meetup_discovery_searches(meetup_session_id, requester_id) WHERE superseded_at IS NULL;
CREATE INDEX meetup_discovery_searches_requester_id_idx ON meetup_discovery_searches(requester_id);

CREATE TABLE meetup_discovery_batches (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  search_id UUID NOT NULL REFERENCES meetup_discovery_searches(id) ON DELETE CASCADE ON UPDATE NO ACTION,
  request_key VARCHAR(128) NOT NULL,
  after_batch_id UUID,
  calculation_id UUID UNIQUE REFERENCES meetup_calculations(id) ON DELETE SET NULL ON UPDATE NO ACTION,
  sequence INTEGER NOT NULL CHECK (sequence > 0),
  input_version INTEGER NOT NULL CHECK (input_version > 0),
  status meetup_discovery_status NOT NULL,
  stage VARCHAR(48) NOT NULL,
  candidate_count INTEGER NOT NULL DEFAULT 0 CHECK (candidate_count BETWEEN 0 AND 10),
  routed_count INTEGER NOT NULL DEFAULT 0 CHECK (routed_count BETWEEN 0 AND candidate_count),
  place_ids UUID[] NOT NULL DEFAULT ARRAY[]::UUID[] CHECK (cardinality(place_ids) <= 10),
  created_at TIMESTAMPTZ(6) NOT NULL DEFAULT now(),
  lease_expires_at TIMESTAMPTZ(6) NOT NULL,
  finished_at TIMESTAMPTZ(6),
  CONSTRAINT meetup_discovery_batch_key UNIQUE (search_id, request_key),
  CONSTRAINT meetup_discovery_batch_sequence_key UNIQUE (search_id, sequence)
);

CREATE UNIQUE INDEX meetup_discovery_one_running_batch ON meetup_discovery_batches(search_id) WHERE status = 'RUNNING';

-- Keep the ledger after catalog deletion and enforce the hard cap even independently of the count.
CREATE TABLE meetup_discovery_places (
  search_id UUID NOT NULL REFERENCES meetup_discovery_searches(id) ON DELETE CASCADE ON UPDATE NO ACTION,
  place_id UUID NOT NULL,
  position INTEGER NOT NULL CHECK (position BETWEEN 1 AND 50),
  PRIMARY KEY (search_id, place_id),
  UNIQUE (search_id, position)
);

COMMIT;
