\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;
SELECT to_regclass('cities.osm') IS NULL AS fresh \gset
\if :fresh
CREATE TABLE cities.osm (LIKE cities.facts);
\copy cities.osm FROM '.places-data/egypt27/cities/osm.csv' CSV
ALTER TABLE cities.osm ADD PRIMARY KEY(source_key);
CREATE TABLE cities.osm_review AS
WITH r AS (SELECT f.*,d.verdict prior, d.reason prior_reason,d.category old_category,t.category, s.place_id linked,
 catalog_fold(f.name) label,ST_SetSRID(ST_Point(f.lon,f.lat),4326) pt
 FROM cities.osm f LEFT JOIN cities.taxonomy t USING(token)
 LEFT JOIN egypt27.decisions d ON d.id=f.source_key AND d.provider='osm'
 LEFT JOIN place_sources s ON s.source_id='osm' AND s.object_type=split_part(f.source_key,':',1) AND s.external_id=split_part(f.source_key,':',2))
SELECT r.*,CASE
 WHEN extra->>'alcohol' IN ('yes','served') OR concat_ws(' ',token,label,extra->>'amenity',extra->>'shop')~'(^|[^a-z])(pub|bar|biergarten|nightclub|casino|shisha|hookah|alcohol|stripclub|brothel|gambling|wine|tobacco)([^a-z]|$)|شيشه|خمور|ديسكو' THEN 'prohibited'
 WHEN extra ?| ARRAY['access:conditional','military','abandoned','disused'] OR extra->>'access' IN ('private','no','permit','staff') THEN 'access'
 WHEN token IS NULL AND (extra ? 'highway' OR extra ? 'building') THEN 'infrastructure'
 WHEN linked IS NOT NULL THEN 'linked'
 WHEN category IS NULL THEN 'unmapped'
 WHEN prior IS NOT NULL THEN 'prior_'||prior
 WHEN label IS NULL OR length(label)<4 THEN 'name'
 ELSE 'new' END disposition FROM r;
ALTER TABLE cities.osm_review ADD PRIMARY KEY(source_key);
CREATE INDEX ON cities.osm_review USING gist(pt);
DO $$ BEGIN IF (SELECT count(*) FROM cities.osm_review)<>118428 THEN RAISE EXCEPTION 'Wrong OSM release'; END IF; END $$;
\endif
SELECT disposition,count(*) FROM cities.osm_review GROUP BY 1;
COMMIT;
