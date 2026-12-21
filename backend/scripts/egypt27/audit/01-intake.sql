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
CREATE SCHEMA IF NOT EXISTS audit27;
REVOKE ALL ON SCHEMA audit27 FROM PUBLIC;
SELECT to_regclass('audit27.raw') IS NULL AS fresh \gset
\if :fresh
CREATE TABLE prior AS SELECT p.id,p.name,p.category_id,p.brand_id,p.area_id,p.location,p.description,v.id IS NOT NULL visible
 FROM places p LEFT JOIN discoverable_places v USING(id);
ALTER TABLE prior ADD PRIMARY KEY(id);
CREATE INDEX ON prior USING gist(location);
DO $$ BEGIN IF (SELECT count(*) FROM prior)<>27034 OR (SELECT count(*) FROM prior WHERE visible)<>25978
 OR (SELECT count(*) FROM metro.decisions m WHERE decision='review' AND NOT EXISTS(SELECT FROM cities.decisions d WHERE d.source_key=m.id AND d.status NOT IN ('requires_verification','insufficient_evidence')))<>63690 THEN RAISE EXCEPTION 'wrong checkpoint'; END IF; END $$;
CREATE TABLE raw AS
WITH d AS (
 SELECT *,row_number() OVER(PARTITION BY provider,id ORDER BY token,latitude,longitude,name) occurrence FROM egypt27.decisions
), intake AS (
 SELECT 1 seq,CASE WHEN d.provider='wikidata' THEN 'wd-national' ELSE 'original-'||d.provider END batch,
 CASE WHEN d.provider='supplement' THEN 'osm' ELSE d.provider END provider,d.id ref,d.occurrence,d.region,d.name,d.address,d.pt,d.token,d.category,
 d.original source_status,d.reason initial_reason,d.verdict gate,coalesce(o.disposition,d.outcome) detail,d.confidence,
 coalesce(d.added_id,o.new_place) created,d.existing_id linked, d.release_id release
 FROM d LEFT JOIN review27.outcomes o USING(provider,id,occurrence)
 UNION ALL
 SELECT 2,'metro-wd','wikidata','item:'||w.qid,row_number() over(partition by w.qid order by w.kind,w.lat,w.lon),g.administrative_code,coalesce(w.en,w.ar),NULL,
 ST_SetSRID(ST_Point(w.lon,w.lat),4326),w.kind,w.category,'claim','typed_entity',CASE WHEN m.pid IS NOT NULL THEN 'eligible' ELSE 'review' END,
 CASE WHEN m.pid IS NOT NULL THEN 'corroborated' WHEN g.id IS NULL THEN 'outside_region' ELSE 'unconfirmed_claim' END,NULL,
 CASE WHEN m.qid<>'Q2583681' THEN m.pid END,NULL,'metro'
 FROM metro.wikidata w LEFT JOIN governorates g ON ST_Contains(g.boundary,ST_SetSRID(ST_Point(w.lon,w.lat),4326))
 LEFT JOIN metro.destinations m ON w.qid=m.qid
 UNION ALL
 SELECT 3,'cities-'||d.provider,d.provider,d.source_key,1,d.region,coalesce(f.name,s.name,b.title),coalesce(f.address,s.address,b.address),d.pt,
 coalesce(f.token,s.token,b.spider),d.category,d.status,d.reason,d.status,d.reason,d.provider_confidence,a.pid,d.linked,
 CASE d.provider WHEN 'alltheplaces' THEN '2026-12-05' ELSE '2026-12-16' END
 FROM cities.decisions d LEFT JOIN cities.facts f USING(source_key) LEFT JOIN cities.osm s USING(source_key)
 LEFT JOIN cities.branch_final b ON b.key=d.source_key LEFT JOIN cities.accepted a USING(source_key)
 UNION ALL SELECT 3,'cities-alltheplaces','alltheplaces',key,1,region,title,address,pt,spider,category,'outside','outside_region','excluded','outside_region',NULL,NULL,NULL,'2026-12-05'
 FROM cities.branch_final WHERE verdict='outside'
)
SELECT i.*,row_number() over(partition by provider,ref order by seq desc,occurrence,batch) latest,
 row_number() over(partition by provider,ref order by seq,occurrence,batch) first_seen,
 row_number() over(partition by provider,ref,batch order by occurrence) in_batch
 FROM intake i;
CREATE INDEX ON raw(provider,ref);
CREATE INDEX ON raw USING gist(pt);
ANALYZE raw;
\endif
SELECT batch,count(*),count(*) FILTER(WHERE first_seen=1) FROM raw GROUP BY 1;
COMMIT;
