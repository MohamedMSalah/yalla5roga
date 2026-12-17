\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_final' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port() <> 15469 OR current_user <> 'fixture' THEN RAISE EXCEPTION 'wrong fixture'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=egypt27,public;
SELECT pg_advisory_xact_lock(271216);
SELECT to_regclass('egypt27.gazetteer') IS NULL AS ingest \gset
\if :ingest
CREATE TABLE gazetteer(ref bigint primary key,label text,ascii_label text,aliases text,lat float8,lon float8,code text,category text,modified date);
\copy gazetteer FROM '.places-data/egypt27/geonames.csv' CSV
CREATE TABLE gazetteer_check AS
WITH sites AS (SELECT f.*, ST_SetSRID(ST_Point(lon,lat),4326) geom,
 ARRAY(SELECT DISTINCT catalog_fold(t) FROM unnest(string_to_array(concat_ws(',',label,ascii_label,aliases),',')) t WHERE length(catalog_fold(t))>3) names
 FROM gazetteer f)
SELECT s.ref,s.category,s.code,g.administrative_code region,a.id area_id,p.id place_id,
 ST_Distance(p.location::geography,s.geom::geography) meters,
 ARRAY[catalog_fold(p.name),catalog_fold(p.name_ar),catalog_fold(p.name_en)] && names AS alias_match
 FROM sites s LEFT JOIN governorates g ON ST_Contains(g.boundary,s.geom)
 LEFT JOIN areas a ON a.governorate_id=g.id AND ST_Contains(a.boundary,s.geom)
 LEFT JOIN discoverable_places p ON p.location && ST_Expand(s.geom,0.0012)
 AND ST_DWithin(p.location::geography,s.geom::geography,100) AND p.category_id=s.category;
\endif
\copy (SELECT region,code,count(distinct ref) records,count(distinct ref) filter(where area_id is not null) with_area,count(distinct ref) filter(where place_id is not null) nearby_category,count(distinct ref) filter(where alias_match) corroborating FROM gazetteer_check GROUP BY 1,2 ORDER BY 1,2) TO '../docs/audit/egypt27/geonames.csv' CSV HEADER
SELECT count(distinct ref),count(distinct ref) filter(where area_id is not null),count(distinct ref) filter(where alias_match) FROM gazetteer_check;
COMMIT;
