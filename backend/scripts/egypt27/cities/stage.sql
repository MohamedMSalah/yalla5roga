\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;
SELECT to_regclass('cities.baseline') IS NULL AS fresh \gset
\if :fresh
CREATE SCHEMA cities;
REVOKE ALL ON SCHEMA cities FROM PUBLIC;
CREATE TABLE cities.baseline AS SELECT p.id,p.area_id,p.brand_id,p.name,p.location,p.category_id,v.id IS NOT NULL visible FROM places p LEFT JOIN discoverable_places v ON p.id=v.id;
ALTER TABLE cities.baseline ADD PRIMARY KEY(id);
DO $$ BEGIN IF (SELECT count(*) FROM cities.baseline)<>26861 OR (SELECT count(*) FROM cities.baseline WHERE visible)<>25813 THEN RAISE EXCEPTION 'Mismatched checkpoint'; END IF; END $$;
CREATE TABLE cities.facts(line int,source_key text,region text,name text,ar text,en text,lon float8,lat float8,token text,basic text,confidence float8,operating text,brand text,qid text,address text,country text,host text,phone_hash text,web_hash text,license text,datasets text,extra jsonb);
\copy cities.facts FROM '.places-data/egypt27/cities/overture.csv' CSV
ALTER TABLE cities.facts ADD PRIMARY KEY(source_key);
CREATE TABLE cities.atp(spider text,ref text,qid text,brand text,name text,ar text,en text,branch text,address text,country text,lon float8,lat float8,host text,hours text,phone_hash text,hash text);
\copy cities.atp FROM '.places-data/egypt27/cities/atp.csv' CSV
CREATE TABLE cities.coverage AS SELECT a.id aid,g.administrative_code region,a.boundary,a.name_en,a.name_ar,g.boundary parent,c.geom comparison
FROM areas a JOIN governorates g ON g.id=a.governorate_id JOIN comparison c ON c.iso=g.administrative_code WHERE g.administrative_code IN ('EG-C','EG-GZ','EG-ALX') AND a.status='verified';
CREATE INDEX ON cities.coverage USING gist(boundary);
CREATE TABLE cities.taxonomy AS SELECT token,min(category) category FROM review27.assessed WHERE verdict='eligible' AND category IS NOT NULL GROUP BY token HAVING count(distinct category)=1;
CREATE INDEX ON cities.taxonomy(token);
CREATE TABLE cities.indexed AS SELECT p.id,p.area_id,p.location,p.category_id,p.brand_id,catalog_fold(p.name) label,catalog_fold(p.address) addr,
 ARRAY_REMOVE(ARRAY[catalog_fold(p.name),catalog_fold(p.name_ar),catalog_fold(p.name_en),catalog_fold(b.name),catalog_fold(b.name_ar),catalog_fold(b.name_en)],NULL) aliases,
 b.identity_key, v.id IS NOT NULL visible FROM places p LEFT JOIN brands b ON b.id=p.brand_id LEFT JOIN discoverable_places v ON v.id=p.id;
CREATE INDEX ON cities.indexed USING gist(location);
CREATE TABLE cities.brand_input AS
WITH pts AS (SELECT a.*,ST_SetSRID(ST_Point(lon,lat),4326) pt,spider||':'||ref key,count(*) over(partition by spider,ref) repeats FROM cities.atp a)
SELECT a.*,g.administrative_code region,t.aid,t.n, b.id brand_id, b.name title,
 CASE a.spider WHEN 'starbucks_mena' THEN 'cafes' WHEN 'paul_arabia' THEN 'bakeries' WHEN 'costa_coffee' THEN 'cafes' ELSE 'fast_food' END category
FROM pts a LEFT JOIN governorates g ON ST_Contains(g.boundary,a.pt)
LEFT JOIN brands b ON b.identity_key='wikidata:'||a.qid OR (a.qid='Q839466' AND b.name='Domino''s')
LEFT JOIN LATERAL (SELECT min(c.aid::text)::uuid aid,count(*) n FROM cities.coverage c WHERE c.region=g.administrative_code AND ST_Contains(c.boundary,a.pt)
 AND ST_Contains(c.comparison,a.pt) AND NOT ST_DWithin(ST_Boundary(c.boundary),a.pt,.00020)) t ON true;
DO $$ BEGIN IF (SELECT count(*) FROM cities.facts)<>191642 OR (SELECT count(*) FROM cities.brand_input)<>341 THEN RAISE EXCEPTION 'Input mismatch'; END IF; END $$;
\endif
COMMIT;
