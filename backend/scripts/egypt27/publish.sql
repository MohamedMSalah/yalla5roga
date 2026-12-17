\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_final' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port() <> 15469 OR current_user <> 'fixture' THEN RAISE EXCEPTION 'wrong fixture'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=egypt27,public;
SELECT pg_advisory_xact_lock(271216);
SELECT to_regclass('egypt27.published') IS NULL AS publish \gset
\if :publish
-- Source-typed raceway with a separately evidenced karting destination is not a residential road.
UPDATE decisions SET verdict='eligible',outcome='existing' WHERE existing_id IS NOT NULL AND original='eligible'
 AND (token='sport=karting' OR reason IN ('mapped','supported_contact_address') AND
 (length(normalized_name)<3 OR name='Bānūrāmā Sittat Uktūbar')) AND verdict<>'eligible';

-- High false-positive strata in the Egyptian sample require independent lexical support.
UPDATE decisions SET verdict='review',outcome='ambiguous_type'
 WHERE verdict='eligible' AND (
 name ~* '(clinic|hospital|pharmacy|مصنع|مدرس[ةه]|عياد[ةه]|صيدلي[ةه]|مستشف[ىي]|medical center|tobacco|vape|مسجد|مركز طبي|^شارع |^ش[.] |عقاري|للعقارات|real estate|compound|كمبوند|للبيع|للايجار|للاستثمار|للتوريدات|للتجهيزات|مقاولات|equipment|online only|delivery only|للتوصيل فقط|خمور|ملهى|disco|night[ -]?club|casino|gambling|adult entertainment)'
 OR (token='historic_site' AND name !~* '(معبد|اثار|آثار|قلعة|حصن|مقبر|متحف|اهرام|هرم|تمثال|سبيل|قصر|بواب[هة]|temple|templo|castle|tomb|museum|citadel|pyramid|palace|monument|fortress|ruins|memorial)')
 OR (token IN ('shopping_mall','shopping_center') AND (name !~* '(مول|سنتر|مجمع|سوق|mall|plaza|shopping|market|center|centre)' OR name ~* 'اجهز|أجهز|ملابس|اكسسوار|مفروشات|furniture'))
 OR (provider='wikidata' AND name !~* '(museum| park$| garden$)') OR
 (category IN ('historical_attractions','shopping_malls','tourist_attractions') AND name ~* 'مطعم|كافيه|restaurant|coffee') OR
 catalog_fold(name) IN ('مطعم','كافيه','مقهي','حديقه','restaurant','cafe','coffee shop','park','mall','beach','gym','library','مكتبه','pizza','bakery','shop','مخبز'));
-- Explicit brand aliases checked during the source review.
UPDATE brand_review SET assessment='source_alias' WHERE assessment='check_conflict' AND EXISTS (
 SELECT FROM decisions d WHERE d.existing_id=place_id AND
 ((brand_review.name='Costa Coffee' AND d.brand='Costa') OR (brand_review.name='Dunkin''' AND d.brand IN ('دانكن','Dunkin'' Donuts'))));
CREATE TABLE corroboration AS
SELECT d.provider,d.id,c.provider supporting_provider,c.id supporting_id,c.existing_id,
 d.phone_hash=c.phone_hash phone,d.web_hash=c.web_hash website,ST_Distance(d.pt::geography,c.pt::geography) meters
 FROM decisions d JOIN candidates c ON ST_DWithin(d.pt,c.pt,0.0005) AND c.category=d.category
 AND catalog_fold(d.name)=ANY(c.aliases) AND d.provider<>c.provider
 WHERE d.reason='low_confidence' AND ST_DWithin(d.pt::geography,c.pt::geography,40);
-- Only isolated two-record components with a second signal enter the merge ledger.
CREATE TABLE links AS
 WITH degree AS (SELECT provider,id,count(*) n FROM
 (SELECT ap provider,ai id FROM pairs UNION ALL SELECT bp,bi FROM pairs) q GROUP BY 1,2)
 SELECT p.*,a.existing_id parent_id
 FROM pairs p JOIN degree x ON x.provider=p.ap AND x.id=p.ai AND x.n=1
 JOIN degree y ON y.provider=p.bp AND y.id=p.bi AND y.n=1
 JOIN decisions a ON a.provider=p.ap AND a.id=p.ai
 JOIN decisions b ON b.provider=p.bp AND b.id=p.bi
 WHERE p.same_name AND p.same_category AND p.meters<=20 AND (p.phone OR p.website OR (p.address AND length(a.address)>=12))
 AND a.area_id=b.area_id AND a.verdict='eligible' AND b.verdict='eligible' AND b.existing_id IS NULL
 AND a.provider<>'wikidata' AND b.provider<>'wikidata'
 AND (a.brand IS NULL OR b.brand IS NULL OR p.same_brand)
 AND (a.existing_id IS NULL OR EXISTS(SELECT FROM discoverable_places dp WHERE dp.id=a.existing_id));
UPDATE decisions d SET outcome='ready' FROM links l WHERE d.provider=l.ap AND d.id=l.ai AND d.existing_id IS NULL;
UPDATE decisions d SET outcome='matched' FROM links l WHERE d.provider=l.bp AND d.id=l.bi;
-- Record the additional policy revision independently from v1 in this rehearsal.
INSERT INTO place_categories(id,name_ar,name_en,category_group_id,icon_key,sort_order,map_pin_asset_key)
SELECT 'bookstores','متاجر الكتب','Bookstores','shopping',icon_key,60,map_pin_asset_key FROM place_categories WHERE id='markets'
UNION ALL SELECT 'juice_shops','محلات العصائر','Juice shops','food_drinks',icon_key,61,map_pin_asset_key FROM place_categories WHERE id='cafes';
UPDATE place_eligibility_policies SET is_active=false WHERE version=1 AND is_active;
INSERT INTO place_eligibility_policies(country_id,version,rules,is_active)
SELECT country_id,2,jsonb_set(rules,'{allowed_categories}',(rules->'allowed_categories')||'["bookstores","juice_shops"]'::jsonb),true FROM place_eligibility_policies WHERE version=1;
INSERT INTO data_sources(id,name,website,default_license,attribution) VALUES ('wikidata','Wikidata','https://www.wikidata.org/','CC0-1.0','Wikidata contributors');
-- Keep historical references. Hold any newly flagged live row instead of deleting it.
CREATE TABLE safety_holds AS SELECT d.existing_id,d.outcome FROM decisions d JOIN discoverable_places p ON p.id=d.existing_id WHERE d.verdict<>'eligible';
INSERT INTO place_suppressions(country_id,place_id,reason,policy_version,evidence)
 SELECT c.id,h.existing_id,'egypt27_review',2,jsonb_build_object('issue',h.outcome,'revision','egypt27-v1') FROM safety_holds h CROSS JOIN countries c WHERE c.iso2='EG';
-- Never replace a pre-existing place. A colliding ID aborts this whole transaction.
UPDATE decisions SET added_id=md5('egypt27-v1:'||provider||':'||id)::uuid WHERE outcome='ready';
CREATE TABLE published AS SELECT d.*,CASE WHEN provider='supplement' THEN 'osm' ELSE provider END source_id
 FROM decisions d WHERE added_id IS NOT NULL;
CREATE UNIQUE INDEX ON published(added_id);
CREATE TABLE new_branches AS
 WITH support AS (
 SELECT d.added_id,b.id bid FROM published d
 JOIN brands b ON b.is_active AND (catalog_fold(d.brand)=catalog_fold(b.name) OR catalog_fold(d.brand)=catalog_fold(b.name_ar) OR catalog_fold(d.brand)=catalog_fold(b.name_en))
 WHERE d.brand IS NOT NULL AND length(catalog_fold(d.brand))>=3 AND
 EXISTS (SELECT FROM places p JOIN decisions e ON p.id=e.existing_id WHERE p.brand_id=b.id AND p.category_id=d.category
 AND catalog_fold(e.brand)=catalog_fold(d.brand) AND NOT ST_DWithin(p.location::geography,d.pt::geography,120))
 )
 SELECT added_id,(array_agg(bid))[1] brand_id FROM support GROUP BY added_id HAVING count(*)=1;
INSERT INTO places(id,area_id,category_id,name,name_ar,name_en,normalized_name,address,normalized_address,latitude,longitude,
 operational_status,publication_status,eligibility_status,eligibility_policy_version,geography_confidence,geography_verified_at,timezone,brand_id)
 SELECT d.added_id,d.area_id,d.category,d.name,d.name_ar,d.name_en,d.normalized_name,d.address,catalog_fold(d.address),d.latitude,d.longitude,
 'unknown','published','eligible',2,1,now(),'Africa/Cairo',b.brand_id FROM published d LEFT JOIN new_branches b USING(added_id);
UPDATE links l SET parent_id=d.added_id FROM decisions d WHERE l.ap=d.provider AND l.ai=d.id AND l.parent_id IS NULL;
CREATE TEMP TABLE source_rows AS SELECT * FROM published
 UNION ALL SELECT d.*,CASE WHEN d.provider='supplement' THEN 'osm' ELSE d.provider END FROM decisions d WHERE d.outcome='matched';
UPDATE source_rows d SET added_id=l.parent_id FROM links l WHERE d.provider=l.bp AND d.id=l.bi;
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
 SELECT source_id,split_part(id,':',1),split_part(id,':',2),added_id,release_id,
 CASE source_id WHEN 'wikidata' THEN 'https://www.wikidata.org/wiki/'||split_part(id,':',2)
 WHEN 'osm' THEN 'https://www.openstreetmap.org/'||replace(id,':','/') ELSE 'https://docs.overturemaps.org/attribution/#places' END,
 coalesce(licenses,'ODbL-1.0'),CASE source_id WHEN 'osm' THEN '© OpenStreetMap contributors — https://www.openstreetmap.org/copyright'
 WHEN 'wikidata' THEN 'Wikidata contributors' ELSE 'Overture Maps Foundation; '||datasets||
 CASE WHEN datasets LIKE '%Foursquare%' THEN '; © 2026 Foursquare Labs, Inc. All rights reserved. See backend/licenses/Foursquare-NOTICE.html.' ELSE '' END END,
 jsonb_build_object('replay','egypt27-v1','provider',provider,'id',id,'category_token',token,'source_confidence',confidence,'brand',brand),1,'active'
 FROM source_rows;
-- Emit only category-derived vibes that have an explicit mapping in existing classification evidence.
WITH mapping AS (SELECT DISTINCT p.category_id,v.vibe_id,v.confidence,v.evidence FROM places p JOIN place_vibes v ON v.place_id=p.id WHERE v.evidence#>>'{reason,rule}'='category:'||p.category_id)
INSERT INTO place_vibes(place_id,vibe_id,confidence,source,evidence)
SELECT DISTINCT ON (d.added_id,m.vibe_id) d.added_id,m.vibe_id,m.confidence,d.source_id,m.evidence FROM published d JOIN mapping m ON d.category=m.category_id ORDER BY d.added_id,m.vibe_id,m.confidence;
CREATE TABLE city_evidence AS
 SELECT a.id area_id,(array_agg(c.ref))[1] city_ref,(array_agg(c.kind))[1] osm_type,(array_agg(c.ar))[1] name_ar,(array_agg(c.en))[1] name_en
 FROM areas a JOIN covered c ON c.parent=a.governorate_id AND ST_Covers(c.geom,a.boundary)
 WHERE c.locality IN ('city','town') AND c.en IS NOT NULL AND c.ar IS NOT NULL GROUP BY a.id HAVING count(*)=1;
\endif
DO $$ BEGIN
 IF EXISTS(SELECT FROM published d LEFT JOIN discoverable_places p ON p.id=d.added_id
 LEFT JOIN areas a ON a.id=p.area_id WHERE (p.id IS NULL AND NOT EXISTS (SELECT FROM place_suppressions h WHERE h.place_id=d.added_id AND h.reason='egypt27_branch_review' AND h.is_active)) OR NOT ST_Contains(a.boundary,p.location) OR d.verdict<>'eligible' OR d.token='highway=residential')
 OR EXISTS(SELECT FROM decisions d JOIN discoverable_places p ON p.id=d.existing_id WHERE d.verdict<>'eligible')
 OR (SELECT count(*) FROM places)<>9410+(SELECT count(*) FROM published)
 OR (SELECT count(*) FROM decisions WHERE original<>'new')<>625420 THEN RAISE EXCEPTION 'publication invariant'; END IF;
END $$;
COMMIT;
