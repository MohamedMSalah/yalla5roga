\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_final' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port() <> 15469 OR current_user <> 'fixture' THEN RAISE EXCEPTION 'wrong fixture'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=egypt27,public;
SELECT pg_advisory_xact_lock(271216);
SELECT to_regclass('egypt27.decisions') IS NULL AS classify \gset
\if :classify
CREATE TABLE wiki(line int primary key,ref text,token text,category text,ar text,en text,lon float8,lat float8);
\copy wiki FROM '.places-data/egypt27/wiki.csv' CSV
CREATE TABLE additions(token text PRIMARY KEY,category text NOT NULL);
INSERT INTO additions VALUES
 ('bookstore','bookstores'),('shop=books','bookstores'),('comic_books_store','bookstores'),
 ('smoothie_juice_bar','juice_shops'),('farmers_market','markets'),('flea_market','markets'),
 ('leisure=sports_hall','sports_centers'),('leisure=golf_course','sports_centers'),
 ('historic=city_gate','historical_attractions'),('leisure=beach_resort','beaches'),
 ('beach_resort','beaches'),('tourism=camp_site','outdoor_attractions');
CREATE TABLE decisions AS
WITH input AS (
 SELECT o.provider,o.id,o.region,o.name,o.name_ar,o.name_en,o.normalized_name,o.brand,o.address,o.latitude,o.longitude,o.release_id,o.token,o.decision original,o.reason,
 coalesce(o.category,k.category) category,o.confidence,r.licenses,r.datasets,r.phone_hash,r.web_hash,r.brand_key,
 CASE
 WHEN r.highway IS NOT NULL OR r.access IN ('private','no') OR r.disused='yes' OR r.building IN ('residential','apartments','house') AND r.amenity IS NULL AND r.tourism IS NULL THEN 'excluded'
 WHEN o.decision='excluded' AND (o.reason<>'outside_taxonomy' OR k.token IS NULL) THEN 'excluded'
 WHEN o.decision='review' AND o.reason<>'activity_unknown' THEN 'review'
 WHEN o.operating_status IS NOT NULL AND o.operating_status<>'open' OR o.name IS NULL OR length(trim(o.normalized_name))<3
 OR o.name ~* '(^|[^a-z])(bar|night[ -]?club|pub|casino|disco|strip club|liquor|wine|adult)([^a-z]|$)|ملهى|ديسكو|خمور|بار |نايت كلوب'
 OR o.provider='overture' AND (r.licenses NOT IN ('CDLA-Permissive-2.0','CC0-1.0,CDLA-Permissive-2.0','Apache-2.0,CDLA-Permissive-2.0') OR r.licenses IS NULL)
 THEN 'review'
 WHEN o.decision='eligible' THEN 'eligible'
 WHEN k.token IS NOT NULL AND (o.provider<>'overture' OR o.confidence>=0.75)
 AND (o.token NOT IN ('tourism=camp_site','leisure=beach_resort','beach_resort','leisure=golf_course') OR r.access IN ('yes','public','customers'))
 THEN 'eligible'
 ELSE 'review' END verdict
 FROM compact_audit.observations o JOIN raw r USING(provider,id,line) LEFT JOIN additions k ON k.token=o.token
 UNION ALL
 SELECT 'wikidata','item:'||ref,b.iso,coalesce(en,ar),ar,en,catalog_fold(coalesce(en,ar)),NULL,NULL,lat,lon,'2026-12-16',token,'new','typed_entity',category,NULL,'CC0-1.0','Wikidata',NULL,NULL,NULL,
 CASE WHEN count(*) OVER(PARTITION BY ref)=1 AND ar IS NOT NULL AND en IS NOT NULL AND token IN ('Q33506','Q207694','Q24354','Q22698') AND b.iso IS NOT NULL THEN 'eligible' ELSE 'review' END
 FROM wiki LEFT JOIN comparison b ON ST_Contains(b.geom,ST_SetSRID(ST_Point(lon,lat),4326))
)
SELECT i.*,ST_SetSRID(ST_Point(longitude,latitude),4326) pt,s.place_id existing_id,
 CASE WHEN verdict='excluded' THEN CASE WHEN original='excluded' THEN reason ELSE 'infrastructure_or_private' END
 WHEN verdict='review' THEN CASE WHEN name IS NULL OR reason='invalid_name' THEN 'missing_name'
 WHEN reason IN ('temporarily_closed','unverified') THEN 'operational_status'
 WHEN reason='mixed_or_ambiguous' THEN 'ambiguous_type'
 WHEN category IS NULL THEN 'missing_category' ELSE 'insufficient_evidence' END
 WHEN s.place_id IS NOT NULL THEN 'existing' ELSE 'geographic_uncertainty' END outcome,
 NULL::uuid area_id, NULL::uuid added_id
FROM input i LEFT JOIN place_sources s ON s.source_id=CASE WHEN provider='supplement' THEN 'osm' ELSE provider END AND s.object_type=split_part(i.id,':',1) AND s.external_id=split_part(i.id,':',2);
CREATE UNIQUE INDEX ON decisions(provider,id) WHERE provider<>'wikidata';
CREATE INDEX ON decisions USING gist(pt) WHERE verdict='eligible';
CREATE INDEX ON decisions(existing_id);
ANALYZE decisions;
CREATE TABLE samples AS SELECT provider,id,region,original,reason,token,verdict,category FROM
 (SELECT *,row_number() OVER(PARTITION BY region,reason ORDER BY md5(provider||id)) rn FROM decisions WHERE original IN ('excluded','review')) x WHERE rn<=3;
-- Spatial join using indexed points. Require an unambiguous interior match in both boundary vintages.
CREATE TABLE assigned AS SELECT d.provider,d.id,(array_agg(a.id))[1] aid
FROM areas a JOIN governorates g ON a.governorate_id=g.id JOIN decisions d ON ST_Contains(a.boundary,d.pt) AND g.administrative_code=d.region
JOIN comparison b ON b.iso=d.region
WHERE a.status='verified' AND g.status='verified' AND d.verdict='eligible' AND ST_Contains(g.boundary,d.pt) AND ST_Contains(b.geom,d.pt)
GROUP BY d.provider,d.id HAVING count(*)=1;
UPDATE decisions d SET area_id=a.aid FROM assigned a WHERE d.provider=a.provider AND d.id=a.id;
CREATE TABLE candidates AS SELECT provider,id,existing_id,pt,category,brand,phone_hash,web_hash,brand_key,
 catalog_fold(address) addr,catalog_fold(name) label,array_remove(ARRAY[catalog_fold(name),catalog_fold(name_en),catalog_fold(name_ar)],NULL) aliases
FROM decisions WHERE (verdict='eligible' AND area_id IS NOT NULL) OR existing_id IS NOT NULL;
CREATE INDEX ON candidates USING gist(pt);
ANALYZE candidates;
CREATE TABLE pairs AS
SELECT a.provider ap,a.id ai,b.provider bp,b.id bi,a.existing_id old_a,b.existing_id old_b,
 ST_Distance(a.pt::geography,b.pt::geography) meters,
 a.category=b.category same_category,a.aliases && b.aliases same_name,a.phone_hash=b.phone_hash phone,a.web_hash=b.web_hash website,
 a.addr=b.addr address,a.brand=b.brand OR a.brand_key=b.brand_key same_brand
 FROM candidates a JOIN candidates b ON (a.provider,a.id)<(b.provider,b.id) AND ST_DWithin(a.pt,b.pt,0.0015)
 WHERE ST_DWithin(a.pt::geography,b.pt::geography,120) AND
 (a.aliases && b.aliases OR a.phone_hash=b.phone_hash OR a.web_hash=b.web_hash OR a.brand_key=b.brand_key
 OR a.category=b.category AND (a.addr=b.addr OR similarity(a.label,b.label)>=0.55 OR ST_DWithin(a.pt::geography,b.pt::geography,18)
 OR a.provider<>b.provider AND (a.label ~ '[ء-ي]')<>(b.label ~ '[ء-ي]'))
 OR a.brand=b.brand);
-- Keep ambiguous matches out of discovery, preserving all source records for review.
UPDATE decisions d SET outcome='potential_duplication' FROM
 (SELECT ap provider,ai id FROM pairs UNION SELECT bp,bi FROM pairs) p
 WHERE d.provider=p.provider AND d.id=p.id AND d.existing_id IS NULL;
UPDATE decisions SET outcome='ready' WHERE verdict='eligible' AND area_id IS NOT NULL AND existing_id IS NULL AND outcome='geographic_uncertainty';
CREATE TABLE brand_review AS
 SELECT b.id,b.name,b.verification_status,p.id place_id,l.basis,
 CASE WHEN p.id IS NULL THEN 'no_branch'
 WHEN catalog_fold(d.brand) IN (catalog_fold(b.name),catalog_fold(b.name_en),catalog_fold(b.name_ar)) THEN 'source_brand'
 WHEN d.brand IS NOT NULL THEN 'check_conflict'
 ELSE 'needs_branch_evidence' END assessment
 FROM brands b LEFT JOIN places p ON b.id=p.brand_id LEFT JOIN decisions d ON d.existing_id=p.id LEFT JOIN compact_audit.branch_links l ON l.place_id=p.id;
\endif
COMMIT;
