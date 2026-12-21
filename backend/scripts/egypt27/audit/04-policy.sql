\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_audit' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=audit27,public;

SET LOCAL jit=off;
SET LOCAL work_mem='96MB';
SELECT to_regclass('audit27.wd') IS NULL AS fresh \gset
\if :fresh
CREATE TABLE policy(version int,token text PRIMARY KEY,category text REFERENCES place_categories(id),requires text);
INSERT INTO policy SELECT 1,token,category,'historical mapping, review access' FROM cities.taxonomy
WHERE category IN (SELECT id FROM place_categories);
INSERT INTO policy SELECT 1,t,k,r FROM (VALUES ('Q33506','museums','public access'),('Q41253','cinemas','operating evidence'),('Q11315','shopping_malls','open complex'),('Q7075','libraries','public access'),('Q1329623','cultural_centers','public access'),('Q22698','parks','public access'),('Q24354','theaters','operating evidence'),('library','libraries','institution evidence'),('bakery','bakeries','customer storefront'),('tourism=museum','museums','public access'),('starbucks_mena','cafes','verified store ID'),('middle_eastern_restaurant','restaurants','specific physical restaurant')) a(t,k,r) ON CONFLICT(token) DO UPDATE SET category=excluded.category,requires=excluded.requires;
CREATE TABLE wd_input(n int primary key,qid text,token text,en text,ar text,lon float8,lat float8,website text,osm text);
\copy wd_input FROM '.places-data/egypt27/audit/institutions.csv' CSV
CREATE TABLE wd AS
WITH src AS (SELECT *,ST_SetSRID(ST_Point(lon,lat),4326) pt,count(*) over(partition by qid) claims FROM wd_input)
SELECT s.*,p.category,g.administrative_code region,x.aid,x.hits,st_contains(b.geom,pt) agree,
 EXISTS(SELECT FROM ledger l WHERE l.provider='wikidata' AND l.ref='item:'||s.qid) old,
 (SELECT count(*) FROM prior q WHERE q.location && ST_Expand(pt,.005) AND
 (q.category_id=p.category OR similarity(catalog_fold(q.name),catalog_fold(s.en))>.4 OR catalog_fold(q.name)=catalog_fold(s.ar)
 OR ST_DWithin(q.location::geography,pt::geography,65))) peers
FROM src s LEFT JOIN policy p USING(token) LEFT JOIN governorates g ON ST_Contains(g.boundary,s.pt)
LEFT JOIN egypt27.comparison b ON b.iso=g.administrative_code
LEFT JOIN LATERAL(SELECT count(*) hits,min(a.id::text)::uuid aid FROM areas a WHERE a.governorate_id=g.id AND ST_Contains(a.boundary,s.pt) AND NOT ST_DWithin(ST_Boundary(a.boundary),s.pt,.0002)) x ON true;
\endif
SELECT count(*),count(distinct qid),count(distinct qid) filter(where not old) FROM wd;
COMMIT;
