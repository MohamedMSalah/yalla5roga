\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_metro' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=metro,review27,egypt27,public;
SELECT to_regclass('metro.decisions') IS NULL AS fresh \gset
\if :fresh
-- Reviewed claims only. Never infer access for historic sites or ambiguous campus facilities.
CREATE TABLE metro.links(qid text,source_key text PRIMARY KEY);
INSERT INTO metro.links VALUES
('Q2583681','relation:16783121'),('Q2583681','place:f1f37518-9816-4ad8-9a90-38fb3913061e'),
('Q112660225','node:9837444613'),('Q112660225','place:40dcb904-e613-43fb-9306-f58aa99b7ab1'),
('Q139267426','node:6832607385'),('Q139267426','place:b1905640-3961-4101-a119-1db309cfe9d4'),
('Q136400091','way:253593226'),('Q136400091','place:0d672f44-43da-43c9-a0fe-8fdd3ae67ea7'),
('Q6866954','place:5fc01173-e542-4825-b8bf-b9d98d96e22f');
CREATE TABLE metro.correction AS SELECT * FROM places WHERE id='2c313bbf-f92f-077f-173a-e73c07021a09'
 AND name='Grand Egyptian Museum' AND address LIKE '%Giza%' AND latitude BETWEEN 26 AND 26.01;
CREATE TABLE metro.destinations AS
SELECT f.qid,CASE WHEN f.qid='Q2583681' THEN (SELECT id FROM metro.correction) ELSE md5('metro-wd-'||qid)::uuid END pid,
 f.aid, f.region, f.pt,f.category,f.en,f.ar
FROM metro.facts f JOIN areas a ON a.id=f.aid
WHERE NOT linked AND NOT prior_claim AND claims=1 AND n=1
 AND (qid IN (SELECT qid FROM metro.links) OR qid='Q134312908')
 AND ST_Contains(a.boundary,f.pt);
ALTER TABLE metro.destinations ADD PRIMARY KEY(qid);
DO $$ BEGIN
 IF (SELECT count(pid) FROM destinations)<>6 OR (SELECT count(*) FROM links l JOIN destinations d USING(qid)
 JOIN pending p ON p.id=l.source_key AND p.category=d.category AND p.aid=d.aid AND p.region=d.region AND p.original_place IS NULL
 AND ST_DWithin(p.pt::geography,d.pt::geography,135))<>9
 OR EXISTS(SELECT FROM destinations d JOIN places p ON p.category_id=d.category AND ST_DWithin(p.location,d.pt::geography,60)
 WHERE p.id<>d.pid AND (catalog_fold(p.name) IN (catalog_fold(d.en),catalog_fold(d.ar)) OR d.category IN ('libraries','cinemas','museums')))
 THEN RAISE EXCEPTION 'Unexpected museum, location or source collision'; END IF;
END $$;
-- Keep the existing museum ID, its original source and complete before image.
UPDATE places p SET area_id=d.aid,latitude=ST_Y(d.pt),longitude=ST_X(d.pt),name_ar=d.ar,name_en=d.en,
 geography_verified_at=now(),updated_at=now() FROM destinations d WHERE p.id=d.pid AND d.qid='Q2583681';
INSERT INTO places(id,area_id,category_id,name,name_ar,name_en,normalized_name,latitude,longitude,
 operational_status,publication_status,eligibility_status,eligibility_policy_version,geography_confidence,geography_verified_at,timezone)
SELECT pid,aid,category,en,ar,en,catalog_fold(en),ST_Y(pt),ST_X(pt),'unknown','published','eligible',2,1,now(),'Africa/Cairo'
FROM destinations WHERE qid<>'Q2583681';
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
SELECT 'wikidata','item',qid,pid,'metro-c89a91ae','https://www.wikidata.org/wiki/'||qid,'CC0-1.0','Wikidata contributors',
 jsonb_build_object('review','metro-v1','qid',qid,'category',category),.95,'active' FROM destinations;
-- Bakeries were held as mixed businesses. Require a consumer-facing source, category,
-- structured address, contact, and one reviewed brand/domain combination.
CREATE TABLE metro.bakery AS
WITH candidates AS (
 SELECT a.*,v.company,v.brand_key expected,md5('metro-ov-'||a.id)::uuid pid
 FROM pending a JOIN (VALUES
 ('lapoire.me','La Poire','^(la poire( egypt)?|لابوار)$','domain:lapoire.me'),
 ('cinnabon-egypt.com','Cinnabon','^cinnabon( mokattam)?$','wikidata:Q1092539'),
 ('auntieannes.com','Auntie Anne''s','^auntie anne','wikidata:Q4822010'),
 ('monginisscakes.com','Monginis','^monginis','wikidata:Q6899504'),
 ('tbsfresh.com','The Bakery Shop','^(tbs|the bakery shop)','domain:tbsfresh.com')
 ) v(domain,company,pattern,brand_key) ON a.host=v.domain AND a.label~v.pattern
 JOIN areas ar ON ar.id=a.aid AND ST_Contains(ar.boundary,a.pt)
 JOIN governorates g ON g.id=ar.governorate_id AND g.administrative_code=a.region AND ST_Contains(g.boundary,a.pt)
 JOIN comparison c ON c.iso=a.region AND ST_Contains(c.geom,a.pt)
 WHERE a.region IN ('EG-C','EG-GZ','EG-ALX') AND a.provider='overture' AND a.token='bakery'
 AND a.category='bakeries' AND a.basic='casual_eatery' AND a.final_disposition='policy_review' AND a.original_place IS NULL
 AND a.geo IN ('core','existing_area') AND a.country='EG' AND a.confidence>=.75 AND a.alt='[]' AND length(trim(a.address))>=14
 AND a.phone_hash IS NOT NULL AND coalesce(a.operating_status,'open')='open'
 AND NOT ST_DWithin(ST_Boundary(ar.boundary),a.pt,.00020)
), blocked AS (
 SELECT a.id FROM candidates a JOIN places p ON ST_DWithin(p.location,a.pt::geography,230)
 WHERE p.category_id='bakeries' AND ST_DWithin(p.location,a.pt::geography,35)
 OR similarity(catalog_fold(p.name),a.label)>.32 OR catalog_fold(p.name)~'(لابوار|لا بوار|سينابون|مونجين|انتي ان|ذا بيكري|cinnabon|la poire|auntie anne|monginis|the bakery shop|^tbs$)'
 UNION SELECT a.id FROM candidates a JOIN assessed x ON x.pt && ST_Expand(a.pt,.0026)
 AND x.id<>a.id AND ST_DWithin(a.pt::geography,x.pt::geography,230)
 WHERE x.host=a.host OR similarity(x.label,a.label)>.35 OR x.label~'(لابوار|لا بوار|سينابون|مونجين|انتي ان|ذا بيكري|cinnabon|la poire|auntie anne|monginis|the bakery shop|^tbs$)'
 UNION SELECT a.id FROM candidates a JOIN assessed x ON a.id<>x.id AND x.host=a.host AND x.addr=a.addr
)
SELECT * FROM candidates WHERE id NOT IN (SELECT id FROM blocked);

INSERT INTO places(id,area_id,category_id,name,name_ar,name_en,normalized_name,address,normalized_address,latitude,longitude,
 operational_status,publication_status,eligibility_status,eligibility_policy_version,geography_confidence,geography_verified_at,timezone)
SELECT pid,aid,category,name,name_ar,name_en,normalized_name,address,catalog_fold(address),latitude,longitude,
'unknown','published','eligible',2,1,now(),'Africa/Cairo' FROM bakery;
-- Match repeated storefront records only when the same unit, host and label agree
-- within 25 m, including a unique visible counterpart. Keep ambiguous pairs unresolved.
CREATE TABLE metro.same_unit AS
WITH possible AS (
 SELECT DISTINCT x.id,p.id pid FROM pending x JOIN places p ON p.category_id=x.category AND p.area_id=x.aid
 AND ST_DWithin(p.location,x.pt::geography,25) AND p.name=x.name AND p.address=x.address
 JOIN discoverable_places v ON v.id=p.id JOIN place_sources s ON s.place_id=p.id
 JOIN assessed a ON a.sid=s.source_id AND a.id=s.object_type||':'||s.external_id AND a.host=x.host
 WHERE x.region IN ('EG-C','EG-GZ','EG-ALX') AND x.final_disposition IN ('identity','policy_review')
 AND x.host IN ('cinnabon-egypt.com','lapoire.me','auntieannes.com','monginisscakes.com','tbsfresh.com')
 AND x.provider='overture' AND x.confidence>=.75 AND x.original_place IS NULL AND x.phone_hash=a.phone_hash
 AND x.label=a.label AND length(x.address)>16 AND x.geo IN ('existing_area','core') AND coalesce(x.operating_status,'open')='open'
 AND NOT EXISTS(SELECT FROM bakery b WHERE b.id=x.id)
)
SELECT id,min(pid::text)::uuid pid FROM possible GROUP BY id HAVING count(*)=1;
CREATE TABLE metro.resolved AS SELECT source_key id,d.pid,'corroborated' basis FROM links JOIN destinations d USING(qid)
UNION ALL SELECT id,pid,'bakery' FROM bakery
UNION ALL SELECT id,pid,'same_unit' FROM same_unit;
ALTER TABLE metro.resolved ADD PRIMARY KEY(id);
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
SELECT sid,split_part(x.id,':',1),split_part(x.id,':',2),r.pid,release_id,
 CASE sid WHEN 'osm' THEN 'https://www.openstreetmap.org/'||replace(x.id,':','/') ELSE 'https://docs.overturemaps.org/attribution/#places' END,
 coalesce(licenses,'ODbL-1.0'),CASE sid WHEN 'osm' THEN '© OpenStreetMap contributors — https://www.openstreetmap.org/copyright'
 ELSE 'Overture Maps Foundation; '||datasets||CASE WHEN datasets LIKE '%Foursquare%' THEN '; © 2026 Foursquare Labs, Inc. All rights reserved. See backend/licenses/Foursquare-NOTICE.html.' ELSE '' END END,
 jsonb_build_object('review','metro-v1','source',x.id,'basis',r.basis,'brand',x.brand),.9,'active'
FROM resolved r JOIN pending x USING(id);
CREATE TABLE metro.decisions AS SELECT x.provider,x.id,x.occurrence,x.region,x.verdict,x.final_disposition previous,
 CASE WHEN r.pid IS NOT NULL THEN r.basis WHEN x.status2='nonvenue_service' AND x.brand IS NULL THEN 'excluded_service'
 ELSE 'review' END decision,r.pid FROM pending x LEFT JOIN resolved r USING(id);
ALTER TABLE metro.decisions ADD PRIMARY KEY(provider,id,occurrence);
-- New brand IDs require separated explicitly branded sources. Domain identity
-- is recorded separately from any claim of independent certification.
CREATE TABLE metro.anchors AS
SELECT DISTINCT p.id,p.category_id,p.name,p.location,p.address,a.host,a.brand,g.administrative_code region,
 CASE WHEN a.host='lapoire.me' AND a.label IN ('la poire','la poire egypt','لابوار')
 AND coalesce(a.brand,'La Poire') IN ('La Poire Egypt','La Poire') THEN 'domain:lapoire.me'
 WHEN a.host='cinnabon-egypt.com' AND a.brand='Cinnabon' AND a.label IN ('cinnabon','cinnabon egypt') THEN 'wikidata:Q1092539'
 WHEN a.host='auntieannes.com' AND p.name='Auntie Anne''s' THEN 'wikidata:Q4822010' END identity_key
 FROM places p JOIN discoverable_places v ON v.id=p.id JOIN areas ar ON ar.id=p.area_id JOIN governorates g ON g.id=ar.governorate_id
 JOIN place_sources s ON s.place_id=p.id JOIN assessed a ON a.sid=s.source_id AND a.id=s.object_type||':'||s.external_id
 WHERE p.category_id IN ('bakeries','dessert_shops','fast_food','cafes') AND p.brand_id IS NULL
 AND g.administrative_code IN ('EG-C','EG-GZ','EG-ALX') AND a.country='EG' AND a.confidence>=.75 AND length(trim(p.address))>=12
 AND a.phone_hash IS NOT NULL AND a.host IN ('lapoire.me','cinnabon-egypt.com','auntieannes.com');
CREATE TABLE metro.attached(id uuid PRIMARY KEY,brand_id uuid NOT NULL,identity_key text NOT NULL,basis text NOT NULL);
DO $$ BEGIN
 IF (SELECT count(*) FROM decisions)<>64930 OR (SELECT count(*) FROM places)<>26858+(SELECT count(*) FROM bakery)
 OR (SELECT count(*) FROM discoverable_places)<>25774+(SELECT count(*) FROM bakery)
 OR (SELECT count(*) FROM place_sources)<>26902+(SELECT count(*) FROM resolved)
 OR EXISTS(SELECT FROM prior b LEFT JOIN places p ON p.id=b.id LEFT JOIN discoverable_places v ON v.id=b.id
 WHERE p.id IS NULL OR b.visible<>(v.id IS NOT NULL) OR b.brand_id IS NOT NULL AND p.brand_id IS DISTINCT FROM b.brand_id)
 OR EXISTS(SELECT FROM destinations d LEFT JOIN discoverable_places v ON v.id=d.pid WHERE v.id IS NULL OR v.area_id<>d.aid)
 THEN RAISE EXCEPTION 'Release count, visibility, linkage or geography mismatch'; END IF;
END $$;
SELECT decision,count(*) FROM decisions GROUP BY 1;
SELECT identity_key,count(*) FROM attached GROUP BY 1;
\endif
COMMIT;
