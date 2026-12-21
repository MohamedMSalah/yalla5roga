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

SELECT to_regclass('audit27.recovered') IS NULL AS fresh \gset
\if :fresh
-- Reviewed identities only. Never cluster arbitrary neighbouring museums.
CREATE TABLE confirmed AS SELECT t.*,l.reason,l.release,l.provider FROM (VALUES
('Q2354677','way:1128059224'),
('Q2354677','place:a05481dc-d660-41ba-8eb1-828a50f18d1d'),
('Q88975334','way:99756106'),
('Q88975334','place:40badc20-03e0-4a0f-888f-a9d1a15e8915'),
('Q12238576','way:429911116'),
('Q12238576','way:429911115'),
('Q16740836','place:99c00d2f-73a0-4131-b3d5-974e9de6d0a9'),
('Q4119527','place:83675a4b-09c7-457c-9b01-44523c0ce666'),
('Q12238614','way:199298087'),
('Q12238614','place:8a61ae2a-ba73-49d2-a217-50134bb2ac90'),
('Q63973129','way:1058766113'),
('Q63973129','node:1947175187'),
('Q141911100','node:12299523401'),
('Q141911100','place:ae9eb2e2-42ba-4a19-93e7-376b0bf71de6'),
('Q97750772','node:4903927825'),
('Q97750772','place:f8975c02-f4a2-43ca-a6bd-2ea27bccf93f'),
('Q122689047','node:664382855')) t(qid,ref) JOIN wd w USING(qid) JOIN ledger l USING(ref)
WHERE latest=1 AND l.pid IS NULL AND l.category='museums' AND l.aid=w.aid AND w.peers=0 AND w.hits=1 AND w.agree AND w.claims=1
AND ST_DWithin(l.pt::geography,w.pt::geography,90);
CREATE TABLE recovered AS
SELECT md5('audit-v1:'||k)::uuid pid,x.* FROM (
SELECT 'item:'||qid k,aid,category,region,pt,en name,ar,en,NULL::text address,NULL::uuid brand_id,NULL::text branch,
 (SELECT reason FROM confirmed c WHERE c.qid=w.qid ORDER BY ref LIMIT 1) reason
FROM wd w WHERE qid IN (SELECT qid FROM confirmed) AND token='Q33506'
UNION ALL SELECT l.ref,l.aid,l.category,l.region,l.pt,f.name,'التابعي الدمياطي','El Tabei El Domiaty',f.address,NULL,NULL,l.reason
FROM ledger l JOIN cities.facts f ON f.source_key=l.ref JOIN cities.coverage a ON a.aid=l.aid
WHERE l.ref='place:2528c31c-c22e-4592-bcbc-27121baae592' AND latest=1 AND l.reason='contact_gate'
AND f.confidence>.91 AND l.pid IS NULL AND ST_Contains(a.comparison,l.pt) AND ST_Contains(a.boundary,l.pt)
UNION ALL SELECT key,aid,category,region,pt,name,ar,en,address,brand_id,address,verdict FROM cities.branch_final
WHERE key='starbucks_mena:locations.starbucks.eg/#15480024' AND verdict='identity' AND address LIKE '%Ground Floor') x;
ALTER TABLE recovered ADD PRIMARY KEY(pid);
INSERT INTO places(id,area_id,category_id,name,name_ar,name_en,normalized_name,address,normalized_address,latitude,longitude,brand_id,branch_name,
 operational_status,publication_status,eligibility_status,eligibility_policy_version,geography_confidence,geography_verified_at,timezone)
SELECT pid,aid,category,name,coalesce(ar,CASE WHEN name~'[ء-ي]' AND name!~'[a-zA-Z]' THEN name END),
 coalesce(en,CASE WHEN name~'[a-zA-Z]' AND name!~'[ء-ي]' THEN name END),catalog_fold(name),address,catalog_fold(address),
 ST_Y(pt),ST_X(pt),brand_id,branch,'unknown','published','eligible',2,1,now(),'Africa/Cairo' FROM recovered;

CREATE TABLE resolved AS
SELECT k ref,pid FROM recovered UNION ALL SELECT ref,pid FROM confirmed JOIN recovered ON k='item:'||qid
UNION ALL SELECT 'starbucks_mena:locations.starbucks.eg/#42078064','37730610-800a-58fa-9634-fd99e85bdbbd'::uuid;
ALTER TABLE resolved ADD PRIMARY KEY(ref);
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
SELECT 'wikidata','item',split_part(k,':',2),pid,'2026-12-18','https://www.wikidata.org/wiki/'||split_part(k,':',2),'CC0-1.0','Wikidata contributors',jsonb_build_object('evidence','audit27.confirmed'),.95,'active'
FROM recovered WHERE k LIKE 'item:%';
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
SELECT 'alltheplaces','branch',key,r.pid,'2026-12-05-13-32-33','https://alltheplaces-data.openaddresses.io/runs/2026-12-05-13-32-33/output.zip','CC0-1.0','All The Places contributors',
 jsonb_build_object('ref',b.ref,'sha256',hash,'brand',qid),.95,'active' FROM cities.branch_final b JOIN resolved r ON key=r.ref;
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
SELECT l.provider,split_part(r.ref,':',1),split_part(r.ref,':',2),r.pid,coalesce(d.release_id,l.release),
CASE WHEN l.provider='osm' THEN 'https://www.openstreetmap.org/'||replace(r.ref,':','/') ELSE 'https://docs.overturemaps.org/attribution/#places' END,
CASE WHEN l.provider='osm' THEN 'ODbL-1.0' ELSE coalesce(f.license,d.licenses) END,
CASE WHEN l.provider='osm' THEN '© OpenStreetMap contributors' ELSE 'Overture Maps Foundation, '||coalesce(f.datasets,d.datasets) END,
jsonb_build_object('ledger',l.row_id,'previous',l.reason),.9,'active'
FROM resolved r JOIN ledger l ON l.ref=r.ref AND l.latest=1 LEFT JOIN egypt27.decisions d ON d.id=r.ref LEFT JOIN cities.facts f ON f.source_key=r.ref
WHERE l.provider IN ('osm','overture');
CREATE TABLE redirects AS SELECT p.id,p2.id canonical,'Open Air Mall Madinaty, shared phone digest, locator, brand, address' evidence
FROM places p JOIN places p2 ON p2.id='37730610-800a-58fa-9634-fd99e85bdbbd'
JOIN cities.branch_final b ON b.ref='locations.starbucks.eg/#42078064' AND b.brand_id=p2.brand_id
JOIN cities.facts f ON f.phone_hash=b.phone_hash AND f.host=b.host
WHERE p.id='5bde5366-a95c-5352-9646-01633e7b6252' AND ST_DWithin(p.location::geography,p2.location::geography,5)
AND f.source_key IN ('place:e1b3a182-1925-408f-bef4-b45f129bf102','place:716bbf75-c5d4-4f1c-96e4-4642e8ce5a40') LIMIT 1;
INSERT INTO place_suppressions(country_id,place_id,reason,policy_version,evidence)
SELECT c.id,d.id,'audit_duplicate_branch',2,to_jsonb(d) FROM redirects d CROSS JOIN countries c WHERE c.iso2='EG';
CREATE TABLE members AS SELECT parent,child FROM cities.complex_members UNION
SELECT 'cb69b17b-1908-327a-52b7-ed528447adbc'::uuid,id FROM places WHERE id IN ('4d2b180e-1385-57f0-b76b-ffe7cb32c9f0','d4c0f499-b500-50a3-8915-081ee2ef6c56') OR id IN (SELECT pid FROM recovered WHERE brand_id IS NOT NULL);
\endif
SELECT count(*) FROM recovered;
DO $$ BEGIN
IF (SELECT count(*) FROM confirmed)<>17 OR (SELECT count(*) FROM recovered JOIN discoverable_places ON id=pid)<>12
OR (SELECT count(*) FROM redirects)<>1 OR (SELECT count(*) FROM discoverable_places)<>25989
OR (SELECT count(*) FROM members JOIN discoverable_places ON id=child WHERE parent='cb69b17b-1908-327a-52b7-ed528447adbc' AND brand_id='47b35c9d-a527-5728-9e5b-89babb148cbf')<>2
OR EXISTS(SELECT FROM prior LEFT JOIN places USING(id) WHERE places.id IS NULL)
THEN RAISE EXCEPTION 'Identity or visibility regression'; END IF; END $$;
COMMIT;
