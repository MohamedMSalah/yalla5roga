-- Run with psql -X against the isolated pilot only. No writes to persistent tables.
\set ON_ERROR_STOP on
\timing on
BEGIN;
SET LOCAL statement_timeout = '6min';
SET LOCAL lock_timeout = '2s';
DO $$
BEGIN
  IF current_database() <> 'yalla_test_pilot' OR inet_server_addr() IS DISTINCT FROM inet '127.0.0.1'
    OR inet_server_port() <> 15469 OR current_user <> 'fixture' THEN
    RAISE EXCEPTION 'Expected the isolated local pilot';
  END IF;
END $$;

-- Preserve native field widths, generated geometry, TOAST behavior and indexes.
-- Deterministically sample *public pilot* data only. Random IDs and numeric suffixes
-- ensure distinct synthetic keys without ever invoking public triggers or sequences.
CREATE TEMP TABLE capacity_places (LIKE public.places INCLUDING GENERATED INCLUDING INDEXES) ON COMMIT DROP;
CREATE TEMP TABLE capacity_sources (LIKE public.place_sources INCLUDING GENERATED INCLUDING INDEXES) ON COMMIT DROP;
CREATE TEMP TABLE capacity_sample ON COMMIT DROP AS
SELECT row_number() OVER (ORDER BY p.id) AS rn, p.id AS original
FROM public.discoverable_places p;
CREATE TEMP TABLE capacity_keys ON COMMIT DROP AS
SELECT gen_random_uuid() AS id, i, s.original
FROM generate_series(1,300000) i
JOIN capacity_sample s ON s.rn = 1 + ((i - 1) % (SELECT count(*) FROM capacity_sample));

INSERT INTO pg_temp.capacity_places (id,area_id,brand_id,category_id,name,name_en,name_ar,normalized_name,
 branch_name,description,address,normalized_address,latitude,longitude,phone,website,timezone,
 operational_status,publication_status,eligibility_status,eligibility_policy_version,geography_confidence,
 geography_verified_at,last_verified_at,featured,manually_managed,created_at,updated_at)
SELECT k.id,p.area_id,p.brand_id,p.category_id,p.name,p.name_en,p.name_ar,p.normalized_name,
 p.branch_name,p.description,p.address,p.normalized_address,p.latitude,p.longitude,
 p.phone,p.website,p.timezone,p.operational_status,p.publication_status,p.eligibility_status,
 p.eligibility_policy_version,p.geography_confidence,p.geography_verified_at,p.last_verified_at,
 p.featured,p.manually_managed,p.created_at,p.updated_at
FROM capacity_keys k JOIN public.places p ON p.id=k.original;
INSERT INTO pg_temp.capacity_sources
SELECT s.source_id,s.object_type,k.i::text||'-'||s.external_id,k.id,s.source_release,
 s.source_url,s.license,s.attribution,s.source_payload,s.match_confidence,s.first_seen_at,
 s.last_seen_at,s.missing_count,s.last_absence_release,s.source_status,s.created_at,s.updated_at
FROM capacity_keys k JOIN public.place_sources s ON s.place_id=k.original;
SELECT (SELECT count(*) FROM capacity_places) places, (SELECT count(*) FROM capacity_sources) sources;
SELECT relname, pg_total_relation_size(oid) total_bytes, pg_indexes_size(oid) index_bytes
FROM pg_class WHERE relnamespace=pg_my_temp_schema() AND relname IN ('capacity_sources','capacity_places');
ROLLBACK;
