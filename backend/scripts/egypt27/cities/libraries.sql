\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;
SELECT to_regclass('cities.library_evidence') IS NULL AS fresh \gset
\if :fresh
-- Only open-release labels, contacts and coordinates contribute data. URLs record manual checks.
CREATE TABLE cities.library_evidence AS
WITH confirmed(external_id,domain,locator,ar,en) AS (VALUES
 ('e8249b7d-217c-410c-a82f-1689973bd918','misralgadeda.org','https://misralgadeda.org/','مكتبة المستقبل','El Mostakbal Library'),
 ('94e0eb0b-ebea-426b-96b0-3da717ff426f','misralgadeda.org','https://misralgadeda.org/','مكتبة مصر الجديدة العامة','Heliopolis Public Library'),
 ('86942355-5103-4f62-8a9e-da5c8def3393','zaiton.mpl.org.eg','https://mpl.org.eg/contact-us/','مكتبة مصر العامة فرع الزيتون','Misr Public Library, Zaytoun'),
 ('f3db4efa-656f-40e2-8ef2-852fd2f5b747','bibalex.org','https://www.bibalex.org/en/center/details/childrenslibrary','مكتبة الأطفال بمكتبة الإسكندرية','Children''s Library, Bibliotheca Alexandrina'),
 ('015e9e1a-6997-4bf5-a134-745f7be0c04a','docp.gov.eg','https://www.youm7.com/story/2018/9/8/3940926','مكتبة الحضارة الإسلامية','Library of Islamic Civilization'))
SELECT k.*,f.source_key,f.address,f.line,f.license,r.pt,r.region,c.aid,md5('dec-ov:'||f.source_key)::uuid pid,
 CASE WHEN k.domain='bibalex.org' THEN '9a97c09f-1f51-4bb1-b8a9-40d76f3734d0'::uuid END parent
FROM confirmed k JOIN cities.facts f ON f.source_key='place:'||k.external_id AND f.host=k.domain
JOIN cities.review r USING(source_key) JOIN cities.coverage c ON c.region=r.region AND ST_Contains(c.boundary,r.pt)
WHERE f.token='library' AND f.confidence>=.90 AND f.country='EG' AND f.extra='[]' AND f.operating IS NULL
 AND r.linked IS NULL AND r.reason='unmapped' AND ST_Contains(c.comparison,r.pt) AND ST_Contains(c.parent,r.pt)
 AND NOT ST_DWithin(ST_Boundary(c.boundary),r.pt,.0002) AND f.address IS NOT NULL
 AND NOT EXISTS(SELECT FROM places p WHERE p.category_id='libraries' AND p.location && ST_Expand(r.pt,.003)
 AND (k.domain<>'bibalex.org' OR p.id<>'9a97c09f-1f51-4bb1-b8a9-40d76f3734d0'))
 AND (k.domain<>'bibalex.org' OR EXISTS(SELECT FROM discoverable_places m WHERE m.id='9a97c09f-1f51-4bb1-b8a9-40d76f3734d0'
 AND m.category_id='libraries' AND ST_DWithin(m.location::geography,r.pt::geography,100)));
ALTER TABLE cities.library_evidence ADD PRIMARY KEY(pid);
INSERT INTO cities.accepted(pid,aid,category,region,pt,name,ar,en,address,provider,source_key)
SELECT pid,aid,'libraries',region,pt,en,ar,en,address,'overture',source_key FROM cities.library_evidence;
INSERT INTO places(id,area_id,category_id,name,name_ar,name_en,normalized_name,address,normalized_address,latitude,longitude,
 operational_status,publication_status,eligibility_status,eligibility_policy_version,geography_confidence,geography_verified_at,timezone)
SELECT pid,aid,'libraries',en,ar,en,catalog_fold(en),address,catalog_fold(address),ST_Y(pt),ST_X(pt),
 'unknown','published','eligible',2,1,now(),'Africa/Cairo' FROM cities.library_evidence;
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
SELECT 'overture','place',external_id,pid,'2026-12-16.0','https://docs.overturemaps.org/attribution/#places',
 license,'Overture Maps Foundation, Overture, meta',jsonb_build_object('row',line,'review','library-check-20261218','verification',locator),.9,'active'
FROM cities.library_evidence;
INSERT INTO cities.profiles(id,area_id,region,name,category_id,address,name_ar,name_en,operational_status,parent,ar,en,loc_ar,loc_en,cat_ar,cat_en,geography,identity_evidence,added_by,description_ar,description_en)
SELECT e.pid,e.aid,e.region,e.en,'libraries',e.address,e.ar,e.en,p.operational_status,e.parent,e.ar,e.en,c.name_ar,c.name_en,
 'مكتبات','Libraries','both_layers','institution_review','overture',
 CASE WHEN e.parent IS NOT NULL THEN 'مساحة لقراءة كتب الأطفال في مكتبة الإسكندرية.'
 ELSE 'يمكنك زيارة '||e.ar||' للقراءة في '||c.name_ar||'.' END,
 CASE WHEN e.parent IS NOT NULL THEN 'Explore children’s books at the Bibliotheca Alexandrina in Alexandria.'
 ELSE 'Plan a reading visit to '||e.en||' in '||c.name_en||'.' END
FROM cities.library_evidence e JOIN cities.coverage c USING(aid) JOIN discoverable_places p ON p.id=e.pid;
UPDATE places p SET description=f.description_en,updated_at=now() FROM cities.profiles f JOIN cities.library_evidence e ON f.id=e.pid WHERE p.id=f.id;
-- Preserve initial observations and old decisions. Do not release unknown mixed retail.
CREATE TABLE cities.reassessment AS
SELECT d.provider,d.source_key,d.status previous,d.reason prior_reason,
 CASE WHEN e.pid IS NOT NULL THEN 'eligible_verified' ELSE 'irrelevant' END status,
 CASE WHEN e.pid IS NOT NULL THEN 'institution_review' ELSE 'non_outing_type' END reason,e.pid
FROM cities.decisions d LEFT JOIN cities.facts f ON f.source_key=d.source_key LEFT JOIN cities.osm s ON s.source_key=d.source_key
LEFT JOIN cities.library_evidence e ON e.source_key=d.source_key
WHERE d.status='insufficient_evidence' AND d.canonical IS NULL AND
 (e.pid IS NOT NULL OR f.extra='[]' AND f.token~'^(clothing_store|furniture_store|beauty_salon|automotive_repair|doctors_office|womens_clothing_store|health_care|preschool|auto_dealer|auto_parts_store|attorney_or_law_firm|advertising_agency|building_or_construction_service|marketing_agency|shoe_store|home_developer|freight_and_cargo_service|jewelry_store|software_development|printing_service|interior_design|beauty_supply_store|laboratory_testing|engineering_service|barber|outpatient_care_facility|mens_clothing_store|computer_store|manufacturer|obstetrics_and_gynecology|architectural_designer|fashion_accessories_store|eyewear_store|contractor|butcher_shop|physical_therapy|commercial_industrial|veterinarian|childrens_clothing_store|fashion_and_apparel_store|elementary_school|cosmetic_dentistry|mattress_store|hair_salon|plastic_and_reconstructive_surgery|telecommunications_company|information_technology_company|dermatology|car_wash|lighting_store|mover|fabric_store|building_supply_store|surgery|financial_service|it_service_and_computer_repair)$'
 OR s.token~'^(amenity=(school|bank|pharmacy|hospital|fuel|bus_station|clinic|parking|police|atm|dentist|doctors|post_office)|shop=(supermarket|clothes|convenience|mobile_phone|car_repair|car|electronics|hardware))$' AND NOT s.extra ?| ARRAY['tourism','leisure','sport']);
ALTER TABLE cities.reassessment ADD PRIMARY KEY(source_key);
UPDATE cities.decisions d SET status=r.status,reason=r.reason,canonical=r.pid,category=CASE WHEN r.pid IS NOT NULL THEN 'libraries' ELSE d.category END
FROM cities.reassessment r WHERE d.source_key=r.source_key;
UPDATE cities.area_decisions d SET status=r.status,reason=r.reason FROM cities.reassessment r WHERE d.source_key=r.source_key;
DO $$ BEGIN
 IF (SELECT count(*) FROM cities.library_evidence)<>5 OR
 (SELECT count(*) FROM cities.reassessment WHERE pid IS NOT NULL)<>5 OR
 (SELECT count(*) FROM cities.profiles)<>15636 THEN RAISE EXCEPTION 'Library evidence changed'; END IF;
END $$;
\endif
SELECT status,count(*) FROM cities.reassessment GROUP BY 1;
COMMIT;
