\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_metro' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=metro,review27,egypt27,public;
SELECT to_regclass('metro.recovered') IS NULL AS fresh \gset
\if :fresh
-- Revisit existing IDs separately. Only the pilot's mixed-business hold is eligible.
CREATE TABLE metro.recovered AS
SELECT p.id,p.name,p.address,x.host,x.region,x.id source_key,s.id hold,s.evidence,
 CASE WHEN x.host='lapoire.me' THEN 'domain:lapoire.me' ELSE 'wikidata:Q1092539' END identity_key,
 CASE WHEN p.id IN ('c2369793-7460-5697-a756-5d538b69a7f4','55f37d1f-4f28-53e5-9ce9-3ee44bde1d55') THEN 'unit_checked' ELSE 'source_brand_and_host' END basis
FROM metro.pending x JOIN places p ON x.original_place=p.id AND x.aid=p.area_id
 JOIN place_suppressions s ON s.place_id=p.id AND s.is_active AND s.reason='mixed_or_ambiguous'
 AND s.evidence->>'scope'='pilot_only'
 JOIN areas a ON a.id=p.area_id AND a.status='verified' AND ST_Contains(a.boundary,p.location)
 JOIN governorates g ON g.id=a.governorate_id AND g.administrative_code=x.region AND ST_Contains(g.boundary,p.location)
 JOIN comparison c ON c.iso=x.region AND ST_Contains(c.geom,p.location)
WHERE x.region IN ('EG-C','EG-GZ','EG-ALX') AND x.provider='overture' AND x.token='bakery' AND p.category_id='bakeries'
 AND x.geo='existing_area' AND x.confidence>=.80 AND x.country='EG' AND x.alt='[]' AND x.basic='casual_eatery'
 AND x.phone_hash IS NOT NULL AND length(trim(p.address))>=15 AND p.brand_id IS NULL
 AND ST_DWithin(x.pt::geography,p.location::geography,10)
 AND coalesce(x.operating_status,'open')='open' AND x.final_disposition='policy_review'
 AND NOT ST_DWithin(ST_Boundary(a.boundary),p.location,.00020)
 AND ((x.host='lapoire.me' AND x.brand='La Poire Egypt' AND p.name IN ('La Poire','La Poire Egypt'))
 OR (x.host='cinnabon-egypt.com' AND x.brand='Cinnabon' AND p.name='Cinnabon'
 AND EXISTS(SELECT FROM nsi WHERE qid='Q1092539' AND label='Cinnabon')))
 AND NOT EXISTS(SELECT FROM places q WHERE q.id<>p.id AND
 ((x.host='lapoire.me' AND q.name~*'(لابوار|لا بوار|la poire)') OR
 (x.host='cinnabon-egypt.com' AND (q.name~*'(سينابون|cinnabon)' OR q.brand_id IN (SELECT id FROM brands WHERE identity_key='wikidata:Q1092539'))))
 AND (q.address=p.address OR ST_DWithin(q.location::geography,p.location::geography,160)))
 AND NOT EXISTS(SELECT FROM place_suppressions other WHERE other.place_id=p.id AND other.is_active AND other.id<>s.id);
ALTER TABLE metro.recovered ADD PRIMARY KEY(id);
INSERT INTO brands(id,name,name_en,name_ar,normalized_name,identity_key,verification_status)
SELECT md5('metro-lapoire')::uuid,'La Poire','La Poire','لابوار','la poire','domain:lapoire.me','unverified'
WHERE (SELECT count(DISTINCT region) FROM recovered WHERE host='lapoire.me')>=2
 AND NOT EXISTS(SELECT FROM brands WHERE normalized_name IN ('la poire','لابوار'));
INSERT INTO brand_markets(brand_id,country_id,name_en,name_ar)
SELECT b.id,c.id,b.name_en,b.name_ar FROM brands b CROSS JOIN countries c
 WHERE b.identity_key='domain:lapoire.me' AND c.iso2='EG';
INSERT INTO metro.attached
SELECT r.id,b.id,r.identity_key,r.basis FROM recovered r JOIN brands b USING(identity_key);
INSERT INTO metro.attached
SELECT a.id,b.id,a.identity_key,'host_and_anchor' FROM anchors a JOIN brands b USING(identity_key)
WHERE a.identity_key='domain:lapoire.me' AND NOT EXISTS(SELECT FROM places p WHERE p.id<>a.id AND
 p.name~*'(لابوار|لا بوار|la poire)' AND (p.address=a.address OR ST_DWithin(p.location::geography,a.location::geography,160)));
UPDATE places p SET brand_id=a.brand_id,updated_at=now() FROM attached a WHERE p.id=a.id AND p.brand_id IS NULL;
UPDATE place_suppressions s SET is_active=false FROM recovered r WHERE s.id=r.hold;
UPDATE metro.decisions d SET decision='recovered_branch',pid=r.id FROM recovered r WHERE d.id=r.source_key;
\endif
DO $$ BEGIN
 IF EXISTS(SELECT FROM recovered r LEFT JOIN discoverable_places v ON r.id=v.id WHERE v.id IS NULL OR v.brand_id IS NULL)
 OR (SELECT count(*) FROM discoverable_places)<>25777+(SELECT count(*) FROM recovered)
 OR EXISTS(SELECT FROM prior x JOIN places p ON x.id=p.id WHERE x.brand_id IS NOT NULL AND p.brand_id IS DISTINCT FROM x.brand_id)
 THEN RAISE EXCEPTION 'Inconsistent branch recovery'; END IF;
END $$;
SELECT region,basis,count(*) FROM recovered GROUP BY 1,2;
SELECT identity_key,count(*) FROM attached GROUP BY 1;
COMMIT;
