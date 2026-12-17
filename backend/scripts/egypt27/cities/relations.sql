\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;
SELECT to_regclass('cities.corroboration') IS NULL AS fresh \gset
\if :fresh
-- Different source records can descend from the same locator. Track lineage separately.
CREATE TABLE cities.corroboration AS
WITH candidates AS (
SELECT o.source_key,'osm' provider,b.target pid,o.region,o.qid,round(ST_Distance(b.pt::geography,o.pt::geography)) meters,
 'osm_brand_qid' basis,o.license,o.datasets,o.line
FROM cities.branch_final b JOIN cities.osm_review o ON o.pt && ST_Expand(b.pt,.0004) AND o.region=b.region
JOIN cities.coverage a ON a.aid=b.aid AND ST_Contains(a.boundary,o.pt)
WHERE b.verdict IN ('new','match') AND o.linked IS NULL AND o.disposition='prior_eligible'
 AND o.qid=b.qid AND ST_DWithin(b.pt::geography,o.pt::geography,30)
 AND (o.category=b.category OR o.category IN ('restaurants','fast_food') AND b.category='fast_food')
UNION ALL
SELECT r.source_key,'overture',b.target,r.region,f.qid,round(ST_Distance(b.pt::geography,r.pt::geography)),
 CASE WHEN f.datasets LIKE '%AllThePlaces%' THEN 'same_locator' ELSE 'brand_domain_or_qid' END,f.license,f.datasets,f.line
FROM cities.branch_final b JOIN cities.review r ON r.pt && ST_Expand(b.pt,.0004) AND r.region=b.region
JOIN cities.facts f USING(source_key) JOIN cities.coverage a ON a.aid=b.aid AND ST_Contains(a.boundary,r.pt)
JOIN cities.policy k USING(source_key)
WHERE b.verdict IN ('new','match') AND r.linked IS NULL AND f.extra='[]' AND f.confidence>=.78
 AND k.disposition IN ('weak','candidate','prior_identity_or_geo') AND f.operating IS NULL
 AND ((f.qid=b.qid) OR (f.qid IS NULL AND f.host=b.host AND b.spider IN ('mcdonalds_eg','starbucks_mena','costa_coffee','paul_arabia')
 AND r.label IN (catalog_fold(b.title),catalog_fold(b.ar),catalog_fold(b.brand))))
 AND ST_DWithin(b.pt::geography,r.pt::geography,30)
 AND (r.category=b.category OR r.category IN ('restaurants','fast_food') AND b.category='fast_food' OR r.category='coffee_shops' AND b.category='cafes')
 AND NOT EXISTS(SELECT FROM cities.accepted q WHERE q.source_key=r.source_key)
), checks AS (SELECT *,count(*) OVER (PARTITION BY source_key) targets,count(*) OVER (PARTITION BY pid,provider) peers FROM candidates)
SELECT * FROM checks WHERE targets=1 AND peers=1;
ALTER TABLE cities.corroboration ADD PRIMARY KEY(source_key);
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
SELECT provider,split_part(source_key,':',1),split_part(source_key,':',2),pid,
 CASE provider WHEN 'osm' THEN 'geofabrik-2026-12-16' ELSE '2026-12-16.0' END,
 CASE provider WHEN 'osm' THEN 'https://www.openstreetmap.org/'||replace(source_key,':','/') ELSE 'https://docs.overturemaps.org/attribution/#places' END,
 license,CASE provider WHEN 'osm' THEN '© OpenStreetMap contributors — https://www.openstreetmap.org/copyright'
 ELSE 'Overture Maps Foundation, '||datasets||CASE WHEN datasets LIKE '%Foursquare%' THEN ', © 2026 Foursquare Labs, Inc. All rights reserved. See backend/licenses/Foursquare-NOTICE.html.' ELSE '' END END,
 jsonb_build_object('review','cities-v1','row',line,'basis',basis,'meters',meters,'brand',qid),.9,'active' FROM cities.corroboration;
CREATE TABLE cities.complex_members AS
WITH candidates AS (
 SELECT p.id child,m.id parent,p.address,round(ST_Distance(p.location::geography,m.location::geography)) meters,
  count(*) OVER (PARTITION BY p.id) complexes
 FROM (VALUES ('ee9fb4ea-a9b5-4955-8df8-3169aaece7c7'::uuid,'mall of arabia|مول العرب'),
 ('cb69b17b-1908-327a-52b7-ed528447adbc','cairo festival (city )?mall|كايرو فيستيفال سيتي مول|كايرو فيستيفال سيتى مول')) t(pid,pattern)
 JOIN discoverable_places m ON m.id=t.pid AND m.category_id='shopping_malls'
 JOIN areas am ON m.area_id=am.id JOIN areas ap ON am.governorate_id=ap.governorate_id
 JOIN discoverable_places p ON p.area_id=ap.id AND p.category_id<>'shopping_malls'
 AND p.address~*t.pattern AND p.address!~*'near|opposite|behind|front of|beside|across|خلف|بجوار|امام|أمام|بجانب|بجوار|مقابل'
 AND ST_DWithin(m.location::geography,p.location::geography,450))
SELECT * FROM candidates WHERE complexes=1;
ALTER TABLE cities.complex_members ADD PRIMARY KEY(child);
ALTER TABLE cities.complex_members ADD CHECK(child<>parent AND meters<=450);
-- Flag possible multi-unit or duplicate tenants for review. Do not automatically merge them.
CREATE TABLE cities.tenant_review AS SELECT a.child,b.child peer,a.parent FROM cities.complex_members a
 JOIN cities.complex_members b ON a.parent=b.parent AND a.child<b.child JOIN places p ON p.id=a.child JOIN places q ON q.id=b.child
 WHERE p.brand_id=q.brand_id OR catalog_fold(p.name)=catalog_fold(q.name) OR similarity(catalog_fold(p.name),catalog_fold(q.name))>.6;
\endif
SELECT basis,count(*) FROM cities.corroboration GROUP BY 1;
SELECT parent,count(*) FROM cities.complex_members GROUP BY 1;
COMMIT;
