\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_audit' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=audit27,public;

SET LOCAL jit=off;
SET LOCAL work_mem='96MB';
SELECT to_regclass('audit27.ledger') IS NULL AS fresh \gset
\if :fresh
-- Pilot evidence is a selected subset, not the full pilot download. Include retained
-- evidence rows and separately identify same-release repeats.
INSERT INTO raw
SELECT 0,'pilot-'||p.provider,p.provider,p.kind||':'||p.external_id,1,p.region,p.evidence->'candidate'->>'name',p.evidence->'candidate'->>'address',p.point,
 NULL,p.evidence->'candidate'->>'category_id',p.evidence->>'status',p.evidence->>'reason','review',p.evidence->>'decision',NULL,NULL,NULL,p.evidence->>'release',
 CASE WHEN r.ref IS NULL THEN 1 ELSE 2 END,0,1
 FROM pilot.evidence p LEFT JOIN raw r ON r.provider=p.provider AND r.ref=p.kind||':'||p.external_id AND r.latest=1;
INSERT INTO raw
SELECT 1,'geonames','geonames',g.ref::text,1,x.region,g.label,NULL,ST_SetSRID(ST_Point(g.lon,g.lat),4326),g.code,g.category,
 'reference','gazetteer_only','review',CASE WHEN bool_or(x.alias_match) THEN 'alias_candidate' ELSE 'gazetteer_only' END,NULL,NULL,NULL,g.modified::text,1,1,1
 FROM egypt27.gazetteer g LEFT JOIN egypt27.gazetteer_check x USING(ref)
 GROUP BY g.ref,g.label,g.lon,g.lat,g.code,g.category,g.modified,x.region;
ALTER TABLE raw ADD COLUMN row_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY;
CREATE TABLE area_parts AS SELECT id aid,ST_Subdivide(boundary,256) geom FROM areas WHERE status='verified';
CREATE INDEX ON area_parts USING gist(geom);
ANALYZE area_parts;
CREATE TABLE geo AS SELECT r.row_id,CASE WHEN count(distinct a.aid)=1 THEN min(a.aid::text)::uuid END aid,count(distinct a.aid) hits
 FROM area_parts a JOIN raw r ON r.pt && a.geom AND ST_Covers(a.geom,r.pt) GROUP BY r.row_id;
ALTER TABLE geo ADD PRIMARY KEY(row_id);
CREATE TABLE attribution AS
SELECT s.place_id pid,s.source_id provider,s.object_type||':'||s.external_id ref,p.visible,p.brand_id,p.category_id actual,p.area_id,p.name current_name,
 coalesce(c.id IS NOT NULL,false) preexisting
FROM place_sources s JOIN prior p ON p.id=s.place_id LEFT JOIN compact_audit.original c ON c.id=p.id;
CREATE UNIQUE INDEX ON attribution(provider,ref);
CREATE TABLE ledger AS
WITH flags AS (
 SELECT r.*,a.pid,a.visible,a.brand_id,a.actual,a.preexisting,g.aid,g.hits,ar.area_type,gu.administrative_code actual_region,
 e.city_ref city,coalesce(r.category,a.actual,'(unmapped)') family,coalesce(r.token,'(no source type)') subtype,
 coalesce(r.gate IN ('eligible','eligible_verified'),false) eligible,
 CASE WHEN r.pt IS NULL THEN 'missing_coordinates'
 WHEN NOT ST_IsValid(r.pt) OR ST_X(r.pt) NOT BETWEEN -180 AND 180 OR ST_Y(r.pt) NOT BETWEEN -90 AND 90 THEN 'invalid_coordinates'
 WHEN r.region IS NULL THEN 'unknown_governorate' WHEN g.hits>1 THEN 'multiple_areas' WHEN g.aid IS NULL THEN 'unknown_area'
 WHEN gu.administrative_code<>r.region OR NOT ST_Covers(gu.boundary,r.pt) THEN 'boundary_conflict' END geo_issue,
 x.building,x.highway, s.reasons,
 CASE WHEN r.provider='osm' AND r.seq=3 THEN os.extra END tags,
 m.decision queue,
 row_number() over(partition by a.pid,CASE WHEN a.pid IS NULL THEN r.row_id END ORDER BY
 CASE WHEN r.created=a.pid THEN 0 WHEN r.seq=1 AND r.linked=a.pid THEN 1 ELSE 2 END, r.seq,r.ref,r.occurrence) origin_rank
 FROM raw r LEFT JOIN attribution a USING(provider,ref) LEFT JOIN geo g USING(row_id)
 LEFT JOIN areas ar ON ar.id=g.aid LEFT JOIN governorates gu ON gu.id=ar.governorate_id LEFT JOIN egypt27.city_evidence e ON e.area_id=g.aid
 LEFT JOIN egypt27.raw x ON r.seq=1 AND x.id=r.ref AND x.provider=CASE WHEN r.batch='original-supplement' THEN 'supplement' ELSE r.provider END
 LEFT JOIN cities.osm os ON r.seq=3 AND r.ref=os.source_key
 LEFT JOIN metro.decisions m ON m.id=r.ref AND m.occurrence=r.occurrence AND m.provider=CASE WHEN r.batch='original-supplement' THEN 'supplement' ELSE r.provider END AND r.seq=1
 LEFT JOIN (SELECT place_id,string_agg(distinct reason,',' order by reason) reasons FROM place_suppressions WHERE is_active GROUP BY 1) s ON s.place_id=a.pid
), classified AS (
SELECT f.*,CASE
 WHEN seq=0 AND provider='overture' THEN 'repeat_release'
 WHEN in_batch>1 THEN 'multiple_claim'
 WHEN gate='duplicate_observation' OR detail IN ('matched','confirmed_match') AND pid IS NOT NULL THEN 'duplicate'
 WHEN pid IS NOT NULL AND NOT visible THEN 'suppressed'
 WHEN pid IS NOT NULL AND created=pid AND origin_rank=1 THEN 'created'
 WHEN pid IS NOT NULL AND NOT preexisting AND origin_rank=1 AND seq=1 AND linked=pid THEN 'early_origin_unproven'
 WHEN pid IS NOT NULL THEN 'linked'
 WHEN initial_reason='temporarily_closed' OR gate='temporarily_closed' THEN 'temporarily_closed'
 WHEN gate='permanently_closed' THEN 'permanently_closed'
 WHEN gate='prohibited' OR initial_reason='prohibited_primary_source' THEN 'prohibited'
 WHEN coalesce(highway,tags->>'highway') IS NOT NULL OR token LIKE 'highway=%' THEN 'infrastructure'
 WHEN coalesce(building,tags->>'building') IN ('house','residential','apartments') THEN 'residential'
 WHEN subtype~'office|government|administrative' AND gate IN ('irrelevant','excluded') THEN 'office'
 WHEN detail='outside_region' THEN 'out_of_scope'
 WHEN initial_reason='private_access' OR detail IN ('access','restricted_access','access_review') THEN 'access'
 WHEN gate='irrelevant' OR initial_reason='irrelevant_activity' THEN 'non_outing'
 WHEN gate='excluded' THEN 'ineligible_type'
 WHEN nullif(trim(name),'') IS NULL OR initial_reason='invalid_name' THEN 'missing_name'
 WHEN detail IN ('identity','weak_match','near_existing_branch','peer_hold','potential_duplication','extended_identity','branch_collision','possible_move','colocated','alias_candidate') THEN 'identity_collision'
 WHEN detail='branch_review' THEN 'branch_conflict'
 WHEN detail='edge' THEN 'edge'
 WHEN detail IN ('parent_conflict','address_conflict') THEN 'boundary_conflict'
 WHEN geo_issue IS NOT NULL THEN geo_issue
 WHEN detail='low_source_confidence' OR initial_reason='low_confidence' THEN 'low_confidence'
 WHEN detail IN ('unmapped','no_supported_category') OR family='(unmapped)' THEN 'unknown_type'
 WHEN detail IN ('conflicting_type','prior_conflict','type','mixed_use') THEN 'conflicting_type'
 WHEN detail IN ('status','status_uncertain') THEN 'status_check'
 WHEN detail='policy_review' THEN 'mixed_activity'
 WHEN detail='pass' THEN 'secondary_screen'
 WHEN detail='weak' AND confidence<.77 THEN 'low_confidence'
 WHEN detail='weak' AND coalesce(length(trim(address)),0)<10 THEN 'address_gate'
 WHEN detail='weak' THEN 'contact_gate'
 ELSE 'identity_evidence' END reason
FROM flags f)
SELECT c.*,CASE WHEN reason IN ('repeat_release','multiple_claim','duplicate') THEN 'duplicate'
 WHEN reason IN ('created','linked','early_origin_unproven','suppressed') THEN reason
 WHEN reason IN ('infrastructure','residential','office','ineligible_type','prohibited','permanently_closed','non_outing','out_of_scope') THEN 'excluded'
 WHEN reason IN ('unknown_type','identity_evidence','missing_name','low_confidence','address_gate','contact_gate') THEN 'insufficient'
 ELSE 'pending' END disposition
FROM classified c;
ALTER TABLE ledger ADD PRIMARY KEY(row_id);
CREATE INDEX ON ledger(provider,ref);
CREATE INDEX ON ledger(pid);
CREATE INDEX ON ledger(aid);
ANALYZE ledger;
\endif
SELECT count(*),count(distinct(provider,ref)),count(distinct pid) FROM ledger;
COMMIT;
