\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;
SELECT to_regclass('cities.accepted') IS NULL AS fresh \gset
\if :fresh
-- Retain the preliminary decision alongside the stricter cross-category pass.
CREATE TABLE cities.branch_final AS
SELECT r.*,CASE
 WHEN basis='new' AND ref IN ('45857','locations.starbucks.eg/#15481319') THEN 'address_conflict'
 WHEN basis='new' AND (address~*'club|نادي|نادى' OR ref='Shooting-Dokki') THEN 'access_review'
 WHEN basis='new' AND EXISTS(SELECT FROM cities.indexed i WHERE
 (i.location && ST_Expand(r.pt,.011) OR (length(r.address)>14 AND strpos(i.addr,catalog_fold(r.address))>0))
 AND (i.brand_id=r.brand_id OR CASE r.spider
 WHEN 'mcdonalds_eg' THEN i.label~'ماك ?د|mc ?don'
 WHEN 'dominos_pizza_eg' THEN i.label~'دومين|domino'
 WHEN 'starbucks_mena' THEN i.label~'ستارب|starbuck'
 WHEN 'costa_coffee' THEN i.label~'كوستا|costa'
 WHEN 'burger_king_eg' THEN i.label~'برجر ك|burger king'
 ELSE i.label~'paul|^بول ' END)) THEN 'extended_identity'
 ELSE basis END verdict FROM cities.resolution r;
CREATE TABLE cities.accepted AS
SELECT pid,aid,category,region,pt,name,ar,en,address,NULL::uuid brand_id,NULL::text branch,'overture' provider,source_key
FROM cities.proposed
UNION ALL SELECT target,aid,category,region,pt,coalesce(name,title),ar,coalesce(en,title),address,brand_id,
 CASE WHEN branch<>title THEN branch WHEN spider='mcdonalds_eg' THEN trim(both ' ' from regexp_replace(ref,'-+',' ','g')) END,
 'alltheplaces',key FROM cities.branch_final WHERE verdict='new';
ALTER TABLE cities.accepted ADD PRIMARY KEY(pid);
INSERT INTO data_sources(id,name,website,default_license,attribution,is_active,configuration)
 VALUES('alltheplaces','All The Places','https://www.alltheplaces.xyz/','CC0-1.0','All The Places contributors',true,'{}');
INSERT INTO places(id,area_id,category_id,name,name_ar,name_en,normalized_name,address,normalized_address,latitude,longitude,brand_id,branch_name,
 operational_status,publication_status,eligibility_status,eligibility_policy_version,geography_confidence,geography_verified_at,timezone)
SELECT pid,aid,category,name,coalesce(ar,CASE WHEN name~'[ء-ي]' AND name!~'[a-zA-Z]' THEN name END),
 coalesce(en,CASE WHEN name~'[a-zA-Z]' AND name!~'[ء-ي]' THEN name END),catalog_fold(name),address,catalog_fold(address),
 ST_Y(pt),ST_X(pt),brand_id,branch,'unknown','published','eligible',2,1,now(),'Africa/Cairo' FROM cities.accepted;
UPDATE places p SET brand_id=b.brand_id,updated_at=now() FROM cities.branch_final b WHERE b.target=p.id AND b.verdict='match' AND p.brand_id IS NULL;
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
SELECT 'alltheplaces','branch',key,target,'2026-12-05-13-32-33','https://alltheplaces-data.openaddresses.io/runs/2026-12-05-13-32-33/output.zip',
 'CC0-1.0','All The Places contributors',jsonb_build_object('spider',spider,'host',host,'ref',ref,'brand',qid,'review',verdict,'sha256',hash),.9,'active'
FROM cities.branch_final WHERE verdict IN ('new','match')
UNION ALL SELECT 'overture','place',split_part(f.source_key,':',2),p.pid,'2026-12-16.0','https://docs.overturemaps.org/attribution/#places',
 f.license,'Overture Maps Foundation, '||f.datasets||CASE WHEN f.datasets LIKE '%Foursquare%' THEN ', © 2026 Foursquare Labs, Inc. All rights reserved. See backend/licenses/Foursquare-NOTICE.html.' ELSE '' END,
 jsonb_build_object('row',f.line,'review','cities-v1','primary',f.token,'providerConfidence',f.confidence),.85,'active'::"place_sources_source_status"
FROM cities.proposed p JOIN cities.facts f USING(source_key);
-- Never rewrite user references to obsolete mall markers. Redirect only in the review ledger.
CREATE TABLE cities.duplicates AS
SELECT p.id,main.id canonical,round(ST_Distance(p.location::geography,main.location::geography)) meters,
 'Mall of Arabia, 6 October, bilingual mall identity + Juhayna address + OSM footprint vicinity' evidence
FROM places p JOIN places main ON main.id='ee9fb4ea-a9b5-4955-8df8-3169aaece7c7'
WHERE p.id IN ('121d49d7-32c5-5dde-9cd8-dc7d7ee5a795','e967c987-37a7-5c69-a2d2-fa5f28fada49')
 AND p.category_id=main.category_id AND main.category_id='shopping_malls' AND p.name~*'Mall of Arabia'
 AND ST_DWithin(p.location::geography,main.location::geography,400);
INSERT INTO place_suppressions(country_id,place_id,reason,policy_version,evidence)
SELECT c.id,h.id,'cities_evidence_conflict',2,to_jsonb(h) FROM cities.holds h CROSS JOIN countries c WHERE c.iso2='EG'
UNION ALL SELECT c.id,d.id,'cities_duplicate_mall',2,to_jsonb(d) FROM cities.duplicates d CROSS JOIN countries c WHERE c.iso2='EG';
DO $$ BEGIN
 IF EXISTS(SELECT FROM cities.baseline b LEFT JOIN places p USING(id) WHERE p.id IS NULL OR p.area_id<>b.area_id OR p.category_id<>b.category_id OR p.name<>b.name OR (b.brand_id IS NOT NULL AND b.brand_id IS DISTINCT FROM p.brand_id))
 OR EXISTS(SELECT FROM cities.accepted x LEFT JOIN discoverable_places p ON p.id=x.pid WHERE p.id IS NULL)
 OR EXISTS(SELECT FROM cities.accepted x JOIN cities.coverage a USING(aid) WHERE x.region<>a.region OR NOT (ST_Contains(a.boundary,x.pt) AND ST_Contains(a.parent,x.pt) AND ST_Contains(a.comparison,x.pt)))
 OR (SELECT count(*) FROM cities.duplicates)<>2 OR (SELECT count(*) FROM discoverable_places)<>25803+(SELECT count(*) FROM cities.accepted)
 THEN RAISE EXCEPTION 'Visibility, original ID, geography or source mismatch'; END IF;
END $$;
\endif
SELECT provider,count(*) FROM cities.accepted GROUP BY 1;
COMMIT;
