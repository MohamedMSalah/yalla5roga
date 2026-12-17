\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;
SELECT to_regclass('cities.review') IS NULL AS fresh \gset
\if :fresh
-- Keep reasons per release, even for observations already linked or unchanged.
CREATE TABLE cities.review AS
WITH inputs AS (
 SELECT f.*,t.category,d.verdict before_status,d.category before_category,d.reason before_reason,d.name before_name,
 s.place_id linked,ST_SetSRID(ST_Point(f.lon,f.lat),4326) pt,catalog_fold(f.name) label,catalog_fold(f.address) addr
 FROM cities.facts f LEFT JOIN cities.taxonomy t USING(token)
 LEFT JOIN egypt27.decisions d ON d.provider='overture' AND d.id=f.source_key
 LEFT JOIN place_sources s ON s.source_id='overture' AND s.object_type='place' AND s.external_id=split_part(f.source_key,':',2)
), gated AS (
SELECT i.*,CASE
 WHEN operating='permanently_closed' THEN 'permanently_closed'
 WHEN operating='temporarily_closed' THEN 'temporarily_closed'
 WHEN concat_ws(' ',token,extra::text,label)~'(^|[^a-z])(bar|pub|bars|disco|alcohol|shisha|hookah|nightclub|night club|wine|liquor|strip club|beer|casino|betting|vape|gambling|tobacco)([^a-z]|$)|ديسكو|خمور|ملهى|ملهي ليلي|شيشه|نايت كلوب' THEN 'prohibited'
 WHEN token~'^(bank|atm|pharmacy|doctor|dentist|clinic|hospital|medical|warehouse|industrial|electronics_store|mobile_phone|gas_station|car_repair|auto_repair|oil_change|grocery_store|supermarket|government_office|corporate_or_business_office|residential|hardware_store|computer_repair|dental_clinic|parking|school|real_estate|law_firm)(_|$)' THEN 'irrelevant'
 WHEN linked IS NOT NULL THEN 'linked'
 WHEN category IS NULL THEN 'unmapped'
 WHEN before_status='excluded' OR (before_category IS NOT NULL AND before_category<>category) THEN 'prior_conflict'
 WHEN before_status='eligible' THEN 'prior_identity_or_geo'
 WHEN before_status='review' AND (before_reason IS DISTINCT FROM 'low_confidence' OR confidence<.85) THEN 'prior_review'
 WHEN extra<>'[]' OR label~'(توريدات|صيدليه|عياده|مستشفي|مسجد|مقاولات|مكتب |شركه |مصنع|ملابس|للبيع|تجاره|تجهيزات|تسويق|توزيع|للمعدات|للتجاره|لصناعه|للادوات|خدمات|استيراد|مدرسه|^شارع |^ميدان |سوبر ماركت|(^| )(store|market|atm|bank|office|pharmacy|hospital|warehouse|apartment|villa|equipment|factory|supplier|delivery|supplies|school|wholesale|tours|lounge|catering|trainer|coaching|smoke|hotel)( |$))' THEN 'mixed_use'
 WHEN category NOT IN ('cafes','coffee_shops','restaurants','fast_food','dessert_shops','ice_cream','juice_shops','cinemas','bowling','escape_rooms','arcades','padel_courts','amusement_parks','trampoline_parks','karting','kids_entertainment','art_galleries','sports_centers') THEN 'access_check'
 WHEN category='sports_centers' AND (token<>'gym' OR label !~ '(gym|fitness|جيم|لياقه)') THEN 'facility_check'
 WHEN length(label)<4 OR length(name)>175 OR label IS NULL OR label IN ('مطعم','كافيه','قهوه','مقهي','cafe','coffee shop','restaurant','مطعم فول') THEN 'name'
 WHEN confidence IS NULL OR confidence<.77 OR (phone_hash IS NULL AND (confidence<.9 OR host IS NULL))
 OR country IS DISTINCT FROM 'EG' OR coalesce(length(trim(address)),0)<10 OR length(address)>350 THEN 'weak'
 ELSE 'candidate' END reason FROM inputs i)
SELECT source_key,region,pt,category,linked,before_status,before_reason,label,addr,reason FROM gated;
ALTER TABLE cities.review ADD PRIMARY KEY(source_key);
CREATE INDEX ON cities.review USING gist(pt);
CREATE INDEX ON cities.review(reason);
CREATE TABLE cities.potential AS
SELECT x.*,f.name,f.ar,f.en,f.phone_hash,f.web_hash,f.host,f.brand,f.qid,f.confidence,f.address,f.token,a.aid,a.n
FROM cities.review x JOIN cities.facts f USING(source_key)
CROSS JOIN LATERAL (SELECT min(aid::text)::uuid aid,count(*) n FROM cities.coverage c
 WHERE c.region=x.region AND ST_Contains(c.boundary,x.pt) AND ST_Contains(c.parent,x.pt)
 AND ST_Contains(c.comparison,x.pt) AND NOT ST_DWithin(ST_Boundary(c.boundary),x.pt,.00020)) a
WHERE x.reason='candidate';
CREATE TABLE cities.screen AS
SELECT x.*,
 CASE WHEN n<>1 THEN 'geography'
 WHEN EXISTS(SELECT FROM cities.indexed p WHERE p.location && ST_Expand(x.pt,.0035)
 AND (p.aliases && ARRAY[x.label,catalog_fold(x.en),catalog_fold(x.ar)] OR similarity(p.label,x.label)>.34
 OR (length(x.label)>5 AND (strpos(p.label,x.label)>0 OR strpos(x.label,p.label)>0))
 OR (p.category_id=x.category AND ST_DWithin(p.location::geography,x.pt::geography,40)))) THEN 'near_canonical'
 WHEN EXISTS(SELECT FROM review27.assessed a WHERE a.pt && ST_Expand(x.pt,.0035)
 AND a.id<>x.source_key AND (a.phone_hash=x.phone_hash OR a.web_hash=x.web_hash OR similarity(a.label,x.label)>.4
 OR a.names && ARRAY[x.label,catalog_fold(x.ar),catalog_fold(x.en)] OR a.addr=x.addr AND a.category=x.category
 OR length(soundkey(x.label))>=4 AND a.phonetic=soundkey(x.label))) THEN 'near_observation'
 WHEN EXISTS(SELECT FROM cities.review a WHERE a.pt && ST_Expand(x.pt,.0035) AND a.source_key<>x.source_key
 AND (similarity(a.label,x.label)>.38 OR (a.category=x.category AND ST_DWithin(a.pt::geography,x.pt::geography,35)))) THEN 'near_peer'
 WHEN EXISTS(SELECT FROM cities.brand_input b WHERE b.pt && ST_Expand(x.pt,.003) AND (b.qid=x.qid OR similarity(catalog_fold(b.title),x.label)>.35)) THEN 'branch_review'
 ELSE 'pass' END gate
FROM cities.potential x;
ALTER TABLE cities.screen ADD PRIMARY KEY(source_key);
\endif
SELECT gate,count(*) FROM cities.screen GROUP BY 1;
COMMIT;
