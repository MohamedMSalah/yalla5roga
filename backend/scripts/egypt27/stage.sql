\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_final' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port() <> 15469 OR current_user <> 'fixture' THEN RAISE EXCEPTION 'wrong fixture'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=egypt27,public;
SELECT pg_advisory_xact_lock(271216);
CREATE SCHEMA IF NOT EXISTS egypt27;
REVOKE ALL ON SCHEMA egypt27 FROM PUBLIC;
CREATE TABLE IF NOT EXISTS raw(provider text,line bigint,id text,licenses text,datasets text,phone_hash text,web_hash text,brand_key text,access text,highway text,building text,disused text,tourism text,amenity text,PRIMARY KEY(provider,id));
SELECT NOT EXISTS(SELECT FROM raw) AS ingest \gset
\if :ingest
\copy raw FROM '.places-data/egypt27/osm.csv' CSV
\copy raw FROM '.places-data/egypt27/supplement.csv' CSV
\copy raw FROM '.places-data/egypt27/overture.csv' CSV
DO $$ BEGIN
 IF (SELECT count(*) FROM raw)<>625420 OR (SELECT count(*) FROM compact_audit.observations JOIN raw USING(provider,id,line))<>625420 THEN RAISE EXCEPTION 'replay mismatch'; END IF;
END $$;
CREATE TEMP TABLE shapes(provider text,kind text,ref text,version text,region text,locality text,ar text,en text,geo text);
\copy shapes FROM '.places-data/egypt27/shapes.csv' CSV
CREATE TABLE polygons AS SELECT provider,kind,ref,version,region,locality,ar,en,ST_Multi(ST_GeomFromGeoJSON(geo)) AS geom FROM shapes;
ALTER TABLE polygons ADD PRIMARY KEY(provider,kind,ref);
CREATE INDEX ON polygons USING gist(geom);
CREATE TABLE covered AS SELECT p.*,g.id AS parent,g.administrative_code AS code
 FROM polygons p JOIN governorates g ON g.status='verified' AND (p.region IS NULL OR p.region=g.administrative_code) AND g.boundary ~ p.geom
 WHERE ST_IsValid(p.geom) AND NOT ST_IsEmpty(p.geom) AND ST_Covers(g.boundary,p.geom);
CREATE INDEX ON covered USING gist(geom);
ANALYZE covered;
\endif
COMMIT;
