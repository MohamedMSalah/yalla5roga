BEGIN;

ALTER TABLE meetup_calculations ADD COLUMN discovery_complete BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE meetup_recommendations ADD COLUMN travel_estimates JSONB;
ALTER TABLE meetup_recommendations DROP CONSTRAINT meetup_recommendations_rank_check;
ALTER TABLE meetup_recommendations ADD CONSTRAINT meetup_recommendations_rank_check CHECK (rank BETWEEN 1 AND 10);

-- Keep the exclusion ledger even if a catalog place is deleted.
CREATE TABLE meetup_discovered_places (
    meetup_session_id UUID NOT NULL REFERENCES meetup_sessions(id) ON DELETE CASCADE ON UPDATE NO ACTION,
    input_version INTEGER NOT NULL,
    place_id UUID NOT NULL,
    PRIMARY KEY (meetup_session_id, input_version, place_id)
);

CREATE INDEX idx_places_meetup_region_uuid ON places (search_region_id, id)
WHERE is_active AND status = 'active';

CREATE FUNCTION clear_stale_meetup_travel_estimates() RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    UPDATE meetup_recommendations SET travel_estimates = NULL
    WHERE calculation_id = NEW.id AND travel_estimates IS NOT NULL;
    RETURN NULL;
END;
$$;

CREATE TRIGGER meetup_clear_stale_travel_estimates
AFTER UPDATE OF calculation_status ON meetup_calculations
FOR EACH ROW WHEN (NEW.calculation_status = 'STALE' AND OLD.calculation_status <> 'STALE')
EXECUTE FUNCTION clear_stale_meetup_travel_estimates();

COMMIT;
