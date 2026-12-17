\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_compact' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port() <> 15469 THEN RAISE EXCEPTION 'wrong fixture'; END IF;
END $$;
CREATE SCHEMA IF NOT EXISTS compact_audit;
CREATE TABLE IF NOT EXISTS compact_audit.original AS SELECT p.*,d.id IS NOT NULL visible FROM places p LEFT JOIN discoverable_places d USING(id);
CREATE TEMP TABLE holds(provider text,id text,reason text) ON COMMIT DROP;
\copy holds FROM '.places-data/national-pilot/compact/policy.csv' CSV HEADER
INSERT INTO place_suppressions(country_id,place_id,reason,policy_version,evidence)
SELECT g.country_id,p.id,h.reason,e.version,'{"scope":"compact_replay"}'::jsonb
FROM holds h JOIN place_sources s ON s.source_id=h.provider AND s.object_type||':'||s.external_id=h.id
JOIN discoverable_places p ON p.id=s.place_id JOIN areas a ON a.id=p.area_id
JOIN governorates g ON g.id=a.governorate_id
JOIN place_eligibility_policies e ON e.country_id=g.country_id AND e.is_active
ON CONFLICT DO NOTHING;
CREATE TEMP TABLE input(provider text,id text,region text,category text,decision text,reason text,previous text,token text,
 latitude float8, longitude float8, normalized_name text,brand text,address text,confidence float8,sha256 text,line bigint,
 PRIMARY KEY(provider,id)) ON COMMIT DROP;
\copy input FROM '.places-data/national-pilot/compact/eligible.csv' CSV HEADER
CREATE TABLE IF NOT EXISTS compact_audit.evidence AS SELECT *,ST_SetSRID(ST_MakePoint(longitude,latitude),4326) point FROM input WITH NO DATA;
CREATE UNIQUE INDEX IF NOT EXISTS evidence_key ON compact_audit.evidence(provider,id);
INSERT INTO compact_audit.evidence SELECT *,ST_SetSRID(ST_MakePoint(longitude,latitude),4326) FROM input ON CONFLICT DO NOTHING;
DO $$ BEGIN IF (SELECT count(*) FROM input)<>38359 OR EXISTS (SELECT 1 FROM input i FULL JOIN compact_audit.evidence e USING(provider,id) WHERE to_jsonb(i) IS DISTINCT FROM (to_jsonb(e)-'point')) THEN RAISE EXCEPTION 'new cohort requires fresh clone'; END IF; END $$;
CREATE INDEX IF NOT EXISTS evidence_point ON compact_audit.evidence USING gist(point);
ANALYZE compact_audit.evidence;
CREATE OR REPLACE VIEW compact_audit.outcomes AS
SELECT e.*,s.place_id,CASE WHEN s.place_id IS NOT NULL THEN CASE WHEN d.id IS NULL THEN 'hidden' ELSE 'linked' END
 WHEN e.previous IS NOT NULL THEN e.previous
 WHEN NOT ST_Covers(g.boundary,e.point) OR g.boundary IS NULL THEN 'boundary'
 WHEN NOT EXISTS(SELECT FROM areas a WHERE a.governorate_id=g.id AND a.status='verified' AND ST_Covers(a.boundary,e.point)) THEN 'area'
 WHEN EXISTS(SELECT FROM places p WHERE ST_DWithin(p.location,e.point,0.0012)
 OR (p.normalized_name=e.normalized_name AND ST_DWithin(p.location,e.point,0.004))) THEN 'existing_neighbor'
 WHEN EXISTS(SELECT FROM compact_audit.evidence q WHERE (q.provider,q.id)<>(e.provider,e.id) AND ST_DWithin(q.point,e.point,0.003)
 AND (q.category=e.category OR q.normalized_name=e.normalized_name OR q.brand=e.brand OR q.address=e.address OR ST_DWithin(q.point,e.point,0.001))) THEN 'peer_neighbor'
 ELSE 'isolated' END outcome
FROM compact_audit.evidence e LEFT JOIN governorates g ON g.administrative_code=e.region AND g.status='verified'
LEFT JOIN place_sources s ON s.source_id=e.provider AND s.object_type=split_part(e.id,':',1) AND s.external_id=split_part(e.id,':',2)
LEFT JOIN discoverable_places d ON d.id=s.place_id;
COMMIT;
\copy (SELECT provider,id,region,category,reason,previous,outcome FROM compact_audit.outcomes ORDER BY provider,id) TO '.places-data/national-pilot/compact/outcomes.csv' CSV HEADER
