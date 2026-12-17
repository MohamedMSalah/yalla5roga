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
SELECT to_regclass('review27.released') IS NULL AS fresh \gset
\if :fresh
-- Reject service-only, non-public and inconsistent physical-location signals.
CREATE TABLE quality_flags AS SELECT a.provider,a.id,
 CASE WHEN b.evidence='close_peer' THEN 'near_existing_branch'
 WHEN a.token IN ('fitness_trainer','boxing_class','swimming_instructor','personal_trainer','baseball_field')
 OR a.label ~ '(شركه |مكتب |مكتبه ادوات|سنترال|مفاعل |مدارس|مدرسه|كهرباء|عماله|البطاريات|للملابس|للادوات|الوميتال|للتجاره|للتدريب|للتوزيع|ميدان |مقر |مصنع|حضان[هة]|للاجهزه|مخزن|عياده|صيدليه|administration|head office|factory|trading company|trainer|(^| )office( |$))' THEN 'service_or_misclassified'
 WHEN a.token IN ('palace','monument','national_park','park') AND a.provider='overture' AND
 a.label !~ '(حديق|منتزه|متنزه|بارك|محميه|متحف|قصر|تمثال|نصب|قلعه|معبد|مزار|museum|monument|palace|garden|park|reserve|memorial)' THEN 'weak_landmark'
 WHEN a.token IN ('tourism=attraction','historic=archaeological_site','historic=ruins','leisure=swimming_pool','leisure=pitch','leisure=playground','natural=beach')
 AND (a.tags->>'access' IN ('members','permit','customers','destination','restricted','military') OR a.tags?'military' OR a.tags->>'building' IN ('house','apartments','residential')) THEN 'restricted_access'
 WHEN a.label ~ '(^| )(مستشفي|مسجد|كنيسه|محاماه|فيلات|مدينه سكنيه|مشروع سكني|للعقارات|مقاولات|للبيع|beer|disco|bar|pub|casino|lounge bar|cabaret|wine|alcohol|nightclub|sportsbar|hookah|shisha|tobacco|vape|strip club)( |$)' THEN 'unsupported_activity'
 END flag
FROM approved a LEFT JOIN proposed_branches b ON b.new_place=a.new_place;
CREATE TABLE released AS
 SELECT a.*,CASE WHEN pb.evidence IN ('source_identifier','source_brand_and_category') THEN pb.brand_id END brand_id
 FROM approved a LEFT JOIN proposed_branches pb ON a.new_place=pb.new_place
 JOIN quality_flags f USING(provider,id)
 WHERE f.flag IS NULL AND NOT EXISTS(SELECT FROM approved t JOIN quality_flags q USING(provider,id)
 WHERE q.flag IS NOT NULL AND (a.target=t.new_place OR t.target=a.new_place));
CREATE UNIQUE INDEX ON released(provider,id);
CREATE UNIQUE INDEX ON released(new_place);
CREATE TABLE outcomes AS
 SELECT a.provider,a.id,a.occurrence,a.region,a.verdict,a.outcome,a.category,a.basis,a.assessment,a.geo,
 a.original_place,r.new_place,r.target,
 CASE WHEN r.new_place IS NOT NULL THEN 'created' WHEN r.target IS NOT NULL THEN 'matched'
 WHEN a.decision='excluded' THEN 'excluded'
 WHEN f.flag IS NOT NULL THEN f.flag
 WHEN a.verdict='review' THEN CASE WHEN EXISTS(SELECT FROM supporting c WHERE (c.provider,c.id,c.occurrence)=(a.provider,a.id,a.occurrence)) THEN 'weak_match' ELSE a.basis END
 WHEN a.outcome='branch_review' THEN 'branch_review'
 WHEN a.geo NOT IN ('core','existing_area') THEN a.geo
 WHEN s.clearance IS NOT NULL AND s.clearance<>'passed' THEN s.clearance
 ELSE 'source_review' END disposition
 FROM assessed a LEFT JOIN released r USING(provider,id,occurrence) LEFT JOIN selection s USING(provider,id)
 LEFT JOIN quality_flags f USING(provider,id)
 WHERE a.verdict='review' OR a.outcome IN ('branch_review','geographic_uncertainty','potential_duplication');
ALTER TABLE outcomes ADD PRIMARY KEY(provider,id,occurrence);
-- Register only geometries used by candidates that passed identity and policy checks.
CREATE TABLE used_areas AS SELECT c.* FROM core c WHERE EXISTS(SELECT FROM released r WHERE r.aid=c.aid AND r.new_place IS NOT NULL);
DO $$ BEGIN
 IF EXISTS(SELECT FROM used_areas c WHERE NOT ST_Covers(c.geom,c.boundary) OR NOT ST_IsValid(c.boundary)
 OR EXISTS(SELECT FROM areas a WHERE ST_Intersects(a.boundary,c.boundary))
 OR EXISTS(SELECT FROM used_areas b WHERE b.aid<>c.aid AND ST_Intersects(b.boundary,c.boundary)))
 THEN RAISE EXCEPTION 'Conflicting verification mask'; END IF;
END $$;
INSERT INTO areas(id,governorate_id,name_ar,name_en,normalized_name,area_type,boundary,center_longitude,center_latitude,status)
SELECT aid,parent,ar,en,lower(en),(CASE WHEN locality='district' THEN 'district' WHEN locality IN ('town','city','village') THEN 'settlement' ELSE 'neighborhood' END)::areas_area_type,
 boundary,ST_X(ST_PointOnSurface(boundary)),ST_Y(ST_PointOnSurface(boundary)),'verified' FROM used_areas;
INSERT INTO area_sources(area_id,provider,object_type,external_id,source_version,license,attribution,evidence,last_synced_at)
SELECT aid,provider,kind,ref,version,CASE WHEN provider='osm' THEN 'ODbL-1.0' ELSE 'CC-BY-3.0-IGO' END,
CASE WHEN provider='osm' THEN '© OpenStreetMap contributors' ELSE 'CAPMAS; OCHA ROMENA/HDX; geoBoundaries' END,
jsonb_build_object('method','review27 conservative verification interior','original_geometry','egypt27.polygons','parent_agreement',ratio,
'comparison','EGY-ADM1-46179711','locality',locality,'arabic_translation',provider='geoboundaries'),now() FROM used_areas;
INSERT INTO places(id,area_id,category_id,name,name_ar,name_en,normalized_name,address,normalized_address,latitude,longitude,
 operational_status,publication_status,eligibility_status,eligibility_policy_version,geography_confidence,geography_verified_at,timezone,brand_id)
 SELECT new_place,aid,category,name,name_ar,name_en,normalized_name,address,catalog_fold(address),latitude,longitude,
 'unknown','published','eligible',2,1,now(),'Africa/Cairo',brand_id FROM released WHERE new_place IS NOT NULL;
INSERT INTO place_sources(source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,match_confidence,source_status)
SELECT sid,split_part(id,':',1),split_part(id,':',2),coalesce(new_place,target),release_id,
 CASE sid WHEN 'wikidata' THEN 'https://www.wikidata.org/wiki/'||split_part(id,':',2)
 WHEN 'osm' THEN 'https://www.openstreetmap.org/'||replace(id,':','/') ELSE 'https://docs.overturemaps.org/attribution/#places' END,
 coalesce(licenses,'ODbL-1.0'),CASE sid WHEN 'osm' THEN '© OpenStreetMap contributors — https://www.openstreetmap.org/copyright'
 WHEN 'wikidata' THEN 'Wikidata contributors' ELSE 'Overture Maps Foundation; '||datasets||
 CASE WHEN datasets LIKE '%Foursquare%' THEN '; © 2026 Foursquare Labs, Inc. All rights reserved. See backend/licenses/Foursquare-NOTICE.html.' ELSE '' END END,
 jsonb_build_object('replay','review27-v1','provider',provider,'id',id,'category_token',token,'source_confidence',confidence,'brand',brand,'basis',basis,'identity',action),
 CASE WHEN target IS NOT NULL THEN .9 ELSE 1 END,'active' FROM released;
WITH mapping AS (SELECT DISTINCT p.category_id,v.vibe_id,v.confidence,v.evidence FROM places p JOIN place_vibes v ON p.id=v.place_id WHERE v.evidence#>>'{reason,rule}'='category:'||p.category_id)
INSERT INTO place_vibes(place_id,vibe_id,confidence,source,evidence)
SELECT DISTINCT ON (d.new_place,m.vibe_id) d.new_place,m.vibe_id,m.confidence,d.sid,m.evidence FROM released d JOIN mapping m ON d.category=m.category_id WHERE d.new_place IS NOT NULL ORDER BY d.new_place,m.vibe_id,m.confidence;
\endif
DO $$ DECLARE held int:=0; BEGIN
 IF to_regclass('review27.final_holds') IS NOT NULL THEN SELECT count(*) INTO held FROM review27.final_holds; END IF;
 IF (SELECT count(*) FROM outcomes)<>82073 OR (SELECT count(*) FROM outcomes WHERE verdict='review')<>64725
 OR (SELECT count(*) FROM places)<>20180+(SELECT count(new_place) FROM released)
 OR (SELECT count(*) FROM discoverable_places)<>19408+(SELECT count(new_place) FROM released)-held
 OR (SELECT count(*) FROM place_sources)<>20198+(SELECT count(*) FROM released)
 OR EXISTS(SELECT FROM baseline b LEFT JOIN places p ON p.id=b.id LEFT JOIN discoverable_places v ON v.id=b.id WHERE p.id IS NULL OR b.brand_id IS DISTINCT FROM p.brand_id OR b.area_id<>p.area_id OR b.category_id<>p.category_id OR b.location<>p.location OR b.visible<>(v.id IS NOT NULL))
 OR EXISTS(SELECT FROM released r LEFT JOIN places p ON p.id=coalesce(r.new_place,r.target)
 LEFT JOIN areas a ON a.id=p.area_id LEFT JOIN governorates g ON g.id=a.governorate_id LEFT JOIN comparison b ON b.iso=g.administrative_code
 WHERE p.id IS NULL OR r.region<>g.administrative_code OR p.category_id<>r.category OR p.area_id<>r.aid
 OR NOT ST_Contains(a.boundary,r.pt) OR NOT ST_Contains(g.boundary,r.pt) OR NOT ST_Contains(b.geom,r.pt)
 OR r.tags?'highway' OR r.tags->>'access' IN ('no','private') OR r.verdict='excluded'
 OR NOT EXISTS(SELECT FROM place_eligibility_policies e WHERE e.country_id=g.country_id AND e.is_active AND (e.rules->'allowed_categories')?r.category))
 THEN RAISE EXCEPTION 'Rehearsal integrity failure'; END IF;
END $$;
COMMIT;
