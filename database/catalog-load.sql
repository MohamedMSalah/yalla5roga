-- Load this pinned snapshot once. Preserve manual changes on replay. A new
-- snapshot requires a reviewed update importer with independent closure evidence.
SELECT count(*)=2 AND bool_and(EXISTS (
 SELECT FROM place_sync_runs r WHERE r.id=(j->>'id')::uuid AND r.status IN ('partial','completed')
 AND r.coverage->>'sha256'=j->>'digest')) AS already_loaded FROM v2_run \gset
\if :already_loaded
 \echo 'Both snapshot receipts already exist. Skipping writes.'
\else
DO $$ BEGIN
 IF EXISTS(SELECT FROM places) OR EXISTS(SELECT FROM place_sync_runs) OR EXISTS(SELECT FROM areas) OR EXISTS(SELECT FROM governorates)
 THEN RAISE EXCEPTION 'Initial importer requires an empty catalog or both exact snapshot receipts'; END IF;
END $$;

INSERT INTO governorates (id,country_id,name_en,name_ar,normalized_name,administrative_code,timezone,boundary,status)
SELECT (j->>'id')::uuid,c.id,j->'names'->>'en',j->'names'->>'ar',lower(j->'names'->>'en'),j->>'region',
 'Africa/Cairo',ST_Multi(ST_SetSRID(ST_GeomFromGeoJSON(j->'geometry'),4326)),'verified'
FROM v2_gov CROSS JOIN countries c WHERE c.iso2='EG';
INSERT INTO governorate_aliases(governorate_id,locale,name,normalized_name)
SELECT (j->>'id')::uuid,'en',j->>'source_name',lower(j->>'source_name') FROM v2_gov WHERE j->>'source_name'<>j->'names'->>'en';
INSERT INTO governorate_sources (governorate_id,provider,object_type,external_id,source_version,license,attribution,evidence,last_synced_at)
SELECT (j->>'id')::uuid,'osm','relation',j->>'external',j->>'version','ODbL-1.0','© OpenStreetMap contributors',
 jsonb_build_object('provider_url','https://www.openstreetmap.org/relation/'||(j->>'external')),now() FROM v2_gov;

INSERT INTO areas (id,governorate_id,name_en,name_ar,normalized_name,area_type,boundary,status)
SELECT (j->>'id')::uuid,(j->>'governorate')::uuid,j->>'en',j->>'ar',lower(j->>'en'),(j->>'kind')::areas_area_type,
 ST_Multi(ST_SetSRID(ST_GeomFromGeoJSON(j->'geometry'),4326)),'verified' FROM v2_area;
INSERT INTO area_sources (area_id,provider,object_type,external_id,source_version,license,attribution,evidence,last_synced_at)
SELECT (j->>'id')::uuid,'geoboundaries','adm2',j->>'external','EGY-ADM2-37247803','CC-BY-3.0-IGO',
 'CAPMAS; OCHA ROMENA/HDX; geoBoundaries',jsonb_build_object('source_components',j->'components','geometry_source','https://www.geoboundaries.org/api/current/gbOpen/EGY/ADM2/'),now()
FROM v2_area;
INSERT INTO area_aliases (area_id,locale,name,normalized_name)
SELECT (j->>'id')::uuid,'en',alias,lower(alias) FROM v2_area CROSS JOIN LATERAL jsonb_array_elements_text(j->'aliases') alias;

INSERT INTO brands (id,name,name_en,name_ar,normalized_name,identity_key,verification_status)
SELECT (j->>'id')::uuid,j->>'name',j->>'en',j->>'ar',lower(j->>'name'),'wikidata:'||(j->>'external'),'verified' FROM v2_brand;
INSERT INTO brand_sources (brand_id,provider,object_type,external_id,verification_status,evidence)
SELECT (j->>'id')::uuid,'wikidata','item',j->>'external','verified',
 jsonb_build_object('method','provider brand identifier and matching Wikidata label or alias','url','https://www.wikidata.org/wiki/'||(j->>'external')) FROM v2_brand;
INSERT INTO brand_markets (brand_id,country_id,name_en,name_ar)
SELECT (j->>'id')::uuid,c.id,j->>'en',j->>'ar' FROM v2_brand CROSS JOIN countries c WHERE c.iso2='EG';

INSERT INTO place_sync_runs (id,source_id,country_id,source_release,status,started_at,coverage_complete,processed_count,coverage)
SELECT (j->>'id')::uuid,j->>'source',c.id,j->>'release','queued',now(),false,(j->>'processed')::int,
 jsonb_build_object('regions',j->'regions','sha256',j->>'digest') FROM v2_run CROSS JOIN countries c WHERE c.iso2='EG';

INSERT INTO places (id,area_id,brand_id,category_id,name,name_en,name_ar,normalized_name,address,normalized_address,
 latitude,longitude,phone,website,timezone,operational_status,publication_status,eligibility_status,eligibility_policy_version,geography_verified_at)
SELECT (j->>'id')::uuid,(j->>'area')::uuid,(j->>'brand_id')::uuid,j->>'category',j->>'name',j->>'en',j->>'ar',j->>'normal',
 nullif(left(j->>'address',1000),''),nullif(lower(left(j->>'address',1000)),''),
 (j->>'lat')::float8,(j->>'lon')::float8,j->>'phone',j->>'website','Africa/Cairo',(j->>'status')::operational_status,
 'published','eligible',1,now() FROM v2_observation WHERE j->>'reason' IS NULL;

INSERT INTO place_sources (source_id,object_type,external_id,place_id,source_release,source_url,license,attribution,source_payload,first_seen_at,last_seen_at,source_status)
SELECT j->>'source',j->>'typ',j->>'external',(j->>'id')::uuid,j->>'release',
 CASE WHEN j->>'source'='osm' THEN 'https://www.openstreetmap.org/'||(j->>'typ')||'/'||(j->>'external') END,
 j->>'license',j->>'attribution',j->'raw',now(),now(),'active' FROM v2_observation WHERE j->>'reason' IS NULL;
INSERT INTO place_import_candidates (run_id,source_id,object_type,external_id,raw_payload,matched_area_id,status,reason)
SELECT (j->>'run')::uuid,j->>'source',j->>'typ',j->>'external',j->'raw',(j->>'area')::uuid,
 CASE WHEN j->>'reason'='prohibited_primary_source' THEN 'rejected' ELSE 'review' END::place_import_candidates_status,j->>'reason'
FROM v2_observation WHERE j->>'reason' IS NOT NULL;
INSERT INTO place_suppressions (country_id,source_id,object_type,external_id,policy_version,reason,evidence,is_active)
SELECT r.country_id,i.source_id,i.object_type,i.external_id,1,i.reason,jsonb_build_object('source_release',r.source_release),true
FROM place_import_candidates i JOIN place_sync_runs r ON r.id=i.run_id WHERE i.reason='prohibited_primary_source';

-- Accept only unambiguous, directly stated 24/7 schedules and EGP prices.
INSERT INTO place_opening_days(place_id,weekday,day_status,source,updated_at)
SELECT p.place_id,d,'open','osm',now() FROM place_sources p CROSS JOIN unnest(enum_range(NULL::weekday)) d
WHERE p.source_id='osm' AND p.source_payload->'tags'->>'opening_hours'='24/7';
INSERT INTO place_opening_intervals(place_id,weekday,opens_at,closes_at,closes_next_day)
SELECT place_id,weekday,'00:00','00:00',true FROM place_opening_days;
INSERT INTO place_prices(place_id,label,amount,currency,pricing_unit,source,evidence)
SELECT place_id,'Admission',substring(source_payload->'tags'->>'charge' from '^[0-9]+[.]?[0-9]*')::numeric,'EGP','admission','osm',
 jsonb_build_object('charge',source_payload->'tags'->>'charge','external_id',external_id)
FROM place_sources WHERE source_id='osm' AND source_payload->'tags'->>'fee'='yes'
 AND source_payload->'tags'->>'charge' ~ '^[0-9]{1,8}([.][0-9]{1,2})? EGP$';

-- Commons imageinfo and original JPEG delivery were checked on 2026-12-02.
-- Match the exact OSM file tag, source ID and depicted coordinates before linking.
CREATE TEMP TABLE reviewed_photos ON COMMIT DROP AS
SELECT gen_random_uuid() asset,s.place_id,s.external_id,v.filename,v.caption,
 'https://upload.wikimedia.org/wikipedia/commons/'||v.bucket||'/'||replace(v.filename,',','%2C') AS url
FROM (VALUES
 ('9379262474','Mostafa_Gad_restaurant_branch_at_Al_Iskandar_Al_Akbar_Street,_Raml_Station,_Alexandria.jpg','7/70','Mostafa Gad restaurant, Raml Station',31.201175,29.901278),
 ('11914887979','Mostafa_Gad_restaurant_branch_at_Ahmed_Oraby_Square,_Alexandria_02.jpg','8/81','Mostafa Gad restaurant, Ahmed Oraby Square',31.198442,29.892732)
) v(osm_id,filename,bucket,caption,lat,lon)
JOIN place_sources s ON s.external_id=v.osm_id AND s.source_id='osm' AND s.object_type='node'
JOIN places p ON p.id=s.place_id
WHERE replace(s.source_payload->'tags'->>'wikimedia_commons',' ','_')='File:'||v.filename
 AND ST_DWithin(ST_SetSRID(ST_MakePoint(v.lon,v.lat),4326)::geography,p.location::geography,15);
INSERT INTO media_assets(id,storage_type,purpose,external_url,mime_type,visibility,status,verified_at)
SELECT asset,'external','place_image',url,'image/jpeg','public','ready',DATE '2026-12-02' FROM reviewed_photos;
INSERT INTO media_provenance(media_asset_id,provider,provider_asset_id,source_url,license,license_url,attribution,
 rights_status,availability_status,rights_evidence,checked_at)
SELECT asset,'wikimedia-commons',filename,'https://commons.wikimedia.org/wiki/File:'||filename,'CC-BY-4.0',
 'https://creativecommons.org/licenses/by/4.0/','Marsupium / Wikimedia Commons','approved','available',
 jsonb_build_object('method','Commons imageinfo.extmetadata plus HTTP HEAD','http_status',200),DATE '2026-12-02' FROM reviewed_photos;
INSERT INTO place_images(place_id,media_asset_id,image_role,caption_en,identity_status,identity_evidence,publication_status)
SELECT place_id,asset,'cover',caption,'verified',jsonb_build_object('osm_node',external_id,'file',filename,'coordinate_tolerance_m',15),'published' FROM reviewed_photos;

INSERT INTO place_sync_regions(run_id,governorate_id,status,processed_count,completed_at)
SELECT (j->>'id')::uuid,g.id,'partial',region.value::int,now()
FROM v2_run CROSS JOIN LATERAL jsonb_each_text(j->'regions') region JOIN governorates g ON g.administrative_code=region.key;
UPDATE place_sync_runs r SET status='partial',completed_at=now(),imported_count=s.n,skipped_count=r.processed_count-s.n
FROM (SELECT j->>'source' source,count(*) FILTER (WHERE j->>'reason' IS NULL)::int n FROM v2_observation GROUP BY 1) s
WHERE r.source_id=s.source;
\endif

