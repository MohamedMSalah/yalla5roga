\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_review' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Review fixture only'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=review27,egypt27,public;
SELECT pg_advisory_xact_lock(270017);
CREATE SCHEMA IF NOT EXISTS review27;
REVOKE ALL ON SCHEMA review27 FROM PUBLIC;
SELECT to_regclass('review27.baseline') IS NULL AS start \gset
\if :start
CREATE TABLE baseline AS SELECT p.id,p.brand_id,p.category_id,p.area_id,p.location,p.name,p.address,v.id IS NOT NULL visible FROM places p LEFT JOIN discoverable_places v ON v.id=p.id;
ALTER TABLE baseline ADD PRIMARY KEY(id);
DO $$ BEGIN
 IF (SELECT md5(string_agg(id::text,',' ORDER BY id)) FROM baseline)<>'0e7b1846ef69c515495a198d5d6f9d38'
 OR (SELECT count(*) FROM baseline WHERE visible)<>19408 OR (SELECT count(*) FROM decisions WHERE verdict='review')<>64725
 THEN RAISE EXCEPTION 'Checkpoint mismatch'; END IF;
END $$;
CREATE TABLE work AS SELECT d.*,row_number() over (partition by d.provider,d.id order by d.token,d.latitude,d.longitude,d.name) occurrence,coalesce(added_id,existing_id) original_place, o.operating_status, o.line,
 CASE WHEN d.provider='supplement' THEN 'osm' ELSE d.provider END sid
 FROM decisions d LEFT JOIN compact_audit.observations o USING(provider,id) WHERE d.verdict<>'excluded';
ALTER TABLE work ADD PRIMARY KEY(provider,id,occurrence);
CREATE INDEX ON work USING gist(pt);
CREATE INDEX ON work(original_place);
CREATE INDEX ON work(outcome);
ANALYZE work;
\endif
\copy (SELECT provider,id,line FROM work WHERE line IS NOT NULL ORDER BY provider,line) TO '.places-data/egypt27/review/scope.csv' CSV
COMMIT;
