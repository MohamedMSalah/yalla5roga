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

CREATE TEMP TABLE ancient(ref text primary key,title text,kind text,quality text,modified text,authors text,path text,x float8,y float8);
\copy ancient FROM '.places-data/egypt27/audit/heritage.csv' CSV
CREATE TEMP TABLE heritage AS WITH pts AS (SELECT *,ST_SetSRID(ST_Point(x,y),4326) pt FROM ancient)
SELECT p.*,g.administrative_code region,a.aid,a.hits,d.id nearby,d.meters
FROM pts p JOIN governorates g ON ST_Contains(g.boundary,p.pt)
LEFT JOIN LATERAL (SELECT count(*) hits,CASE WHEN count(*)=1 THEN min(id::text)::uuid END aid FROM areas WHERE governorate_id=g.id AND ST_Contains(boundary,p.pt)) a ON true
LEFT JOIN LATERAL (SELECT id,round(ST_Distance(location::geography,p.pt::geography)) meters FROM discoverable_places
WHERE category_id IN ('historical_attractions','museums','tourist_attractions') AND location && ST_Expand(p.pt,.004)
AND ST_DWithin(location::geography,p.pt::geography,300) ORDER BY location <-> p.pt,id LIMIT 1) d ON true;
\copy (select ref,title,kind,quality,modified,authors,path,region,aid,hits,nearby,meters from heritage order by ref) TO '.places-data/egypt27/audit/heritage-evidence.csv' CSV HEADER

\copy (select region,aid,kind,quality,count(*) n,count(nearby) nearby_canonical,min(ref) example from heritage group by 1,2,3,4 order by 1,2,3,4) TO '../docs/audit/egypt27/reconciliation/heritage-coverage.csv' CSV HEADER

SELECT count(*),count(distinct ref),count(nearby),count(distinct region),count(aid),count(distinct aid) FROM heritage;
ROLLBACK;
