\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_review' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Review fixture only'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=review27,egypt27,public;
SELECT pg_advisory_xact_lock(270017);
SELECT to_regclass('review27.assessed') IS NULL AS fresh \gset
\if :fresh
-- A consonant skeleton may block a merge. It can never establish identity.
CREATE FUNCTION soundkey(s text) RETURNS text LANGUAGE sql IMMUTABLE STRICT AS $$
 SELECT regexp_replace(regexp_replace(
 translate(replace(replace(replace(catalog_fold(s),'sh','ش'),'kh','خ'),'gh','غ'),
 'بتثجحخدذرزسشصضطظعغفقكلمنهوية','bttghxdtrzsssdtdagfkklmnhwia'),
 '[aeiouyw ء-ي0-9]','','g'), '(.)\1+', '\1','g')
$$;
-- Non-venue evidence is kept separate from weak venue signals and policy holds.
CREATE TABLE assessed AS
WITH facts AS (
 SELECT w.*,s.geo,s.aid,x.tags,x.host,x.brand_qid,x.wikidata,x.country,x.basic,x.alt,x.hours,x.social,
  catalog_fold(w.name) label,catalog_fold(w.address) addr,
  ARRAY(SELECT DISTINCT t FROM (SELECT catalog_fold(n) t FROM unnest(ARRAY[w.name,w.name_ar,w.name_en] ||
   ARRAY(SELECT jsonb_array_elements_text(x.aliases))) n) names WHERE length(t)>=3 ORDER BY t) names
 FROM work w LEFT JOIN extra x USING(provider,id) LEFT JOIN spatial s USING(provider,id,occurrence)
), rules AS (
 SELECT f.*,
 CASE
 WHEN verdict<>'review' THEN 'prior_eligible'
 WHEN tags ?| ARRAY['public_transport','railway','bus','aeroway'] AND NOT tags ?| ARRAY['tourism','amenity','leisure','historic'] THEN 'transport_feature'
 WHEN tags ?| ARRAY['power','waterway','military','industrial','construction'] AND NOT tags ?| ARRAY['tourism','leisure','historic'] THEN 'utilities_or_industry'
 WHEN tags->>'landuse' IN ('residential','industrial','military','cemetery','construction','farmland','farmyard','basin','religious','orchard','quarry','landfill','grass','meadow','railway','commercial','retail')
 AND NOT tags ?| ARRAY['amenity','shop','tourism','leisure','sport','historic'] THEN 'land_use_only'
 WHEN tags ? 'office' AND NOT tags ?| ARRAY['amenity','leisure','tourism','historic','shop','club'] THEN 'office_only'
 WHEN tags->>'man_made' IN ('tower','mast','pipeline','water_tower','water_well','works','pumping_station','chimney','storage_tank','wastewater_plant','reservoir_covered','silo') AND NOT tags ? 'tourism' THEN 'infrastructure'
 WHEN token IN ('smoke_and_vape_store','hookah_bar','sports_bar','liquor_store','betting_shop','strip_club','adult_entertainment_venue') THEN 'prohibited_activity'
 WHEN token IN ('professional_service','party_and_event_planning','food_delivery_service','government_office','restaurant_equipment_and_supply','industrial_company','sport_league','wedding_planning','grocery_store','real_estate_agent','school','housing_development','electronics_store','car_dealership') THEN 'service_not_destination'
 WHEN label IS NULL OR length(label)<3 THEN 'name_evidence'
 WHEN operating_status IS NOT NULL AND operating_status<>'open' OR outcome='operational_status' THEN 'status_uncertain'
 WHEN provider='wikidata' AND count(*) OVER(PARTITION BY provider,id)>1 THEN 'multiple_entity_claims'
 WHEN outcome='missing_category' AND (token IS NULL OR token='shopping') AND label ~ '(^| )(عياده|صيدليه|مستشفي|للمقاولات|للعقارات|محامي|للمحاماه|للملابس|للاحذيه|pharmacy|dentist|dental clinic|real estate agency|law firm|clothing store|medical lab|medical center)( |$)'
 AND label !~ '(مطعم|مول|كافيه|mall|cafe|restaurant|متحف)' THEN 'explicit_nonvenue_service'
 WHEN outcome='missing_category' AND tags->>'place' IS NOT NULL AND NOT tags ?| ARRAY['tourism','leisure','amenity'] THEN 'settlement_only'
 WHEN reason='mixed_or_ambiguous' THEN 'policy_review'
 WHEN outcome='ambiguous_type' THEN 'conflicting_type'
 WHEN outcome='missing_category' THEN 'no_supported_category'
 WHEN reason='outside_taxonomy' AND token IN ('bookstore','comic_books_store','smoothie_juice_bar','flea_market','farmers_market')
   AND provider='overture' AND confidence>=.60 AND phone_hash IS NOT NULL AND length(trim(address))>=10
   AND host IS NOT NULL AND country='EG' AND alt='[]' AND category IS NOT NULL
   AND label !~ '(خمور|شيشه|مدرسه|توريدات|ادوات مكتبيه|صيدليه|تجهيز|casino|night club|equipment|wholesale|supplies|stationery|vape|pub|liquor)'
   AND (confidence>=.7 OR label ~ '(عصير|عصاير|عصائر|juice|smoothie|كتب|كتاب|book|comics|سوق|market)') THEN 'typed_contact_address_web'
 WHEN reason='low_confidence' THEN 'low_source_confidence'
 ELSE 'evidence_missing' END basis
 FROM facts f
)
SELECT r.*,CASE WHEN basis IN ('transport_feature','utilities_or_industry','land_use_only','office_only','infrastructure','prohibited_activity','service_not_destination','explicit_nonvenue_service','settlement_only') THEN 'excluded'
 WHEN basis IN ('typed_contact_address_web','prior_eligible') THEN 'eligible' ELSE 'review' END decision,
 CASE WHEN basis IN ('name_evidence','status_uncertain','multiple_entity_claims','policy_review','conflicting_type','no_supported_category','low_source_confidence','evidence_missing') THEN 'unresolved'
 WHEN basis IN ('explicit_nonvenue_service','typed_contact_address_web') THEN 'moderate'
 WHEN basis='prior_eligible' THEN 'inherited' ELSE 'high' END assessment,
 soundkey(label) phonetic
FROM rules r;
ALTER TABLE assessed ADD PRIMARY KEY(provider,id,occurrence);
CREATE INDEX ON assessed USING gist(pt);
CREATE INDEX ON assessed(original_place);
CREATE INDEX ON assessed(basis);
ANALYZE assessed;
\endif
COMMIT;
