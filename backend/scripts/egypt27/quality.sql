\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_final' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port() <> 15469 OR current_user <> 'fixture' THEN RAISE EXCEPTION 'wrong fixture'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=egypt27,public;
SELECT pg_advisory_xact_lock(271216);
-- Compare against canonical positions too. An observation can have a corrected map pin.
SELECT to_regclass('egypt27.branch_conflicts') IS NULL AS validate \gset
\if :validate
CREATE TABLE branch_conflicts AS SELECT n.added_id,n.brand_id,x.id other_id,
 ST_Distance(p.location::geography,x.location::geography) meters
 FROM new_branches n JOIN places p ON p.id=n.added_id JOIN places x ON x.id<>p.id
 AND x.brand_id=n.brand_id AND x.location && ST_Expand(p.location,.0015)
 AND ST_DWithin(p.location::geography,x.location::geography,120);
INSERT INTO place_suppressions(country_id,place_id,reason,policy_version,evidence)
 SELECT DISTINCT c.id,b.added_id,'egypt27_branch_review',2,jsonb_build_object('issue','close_canonical_branch','revision','egypt27-v1')
 FROM branch_conflicts b CROSS JOIN countries c WHERE c.iso2='EG';
UPDATE places p SET brand_id=NULL,updated_at=now() WHERE p.id IN (SELECT added_id FROM branch_conflicts);
UPDATE decisions SET outcome='branch_review' WHERE added_id IN (SELECT added_id FROM branch_conflicts);
\endif
CREATE INDEX IF NOT EXISTS decisions_added_idx ON decisions(added_id) WHERE added_id IS NOT NULL;
DO $$ BEGIN
 IF EXISTS(SELECT FROM discoverable_places p JOIN branch_conflicts b ON b.added_id=p.id)
 OR EXISTS(SELECT FROM discoverable_places p JOIN decisions d ON d.existing_id=p.id OR d.added_id=p.id WHERE d.verdict<>'eligible')
 OR EXISTS(SELECT FROM published d JOIN places p ON p.id=d.added_id JOIN areas a ON p.area_id=a.id JOIN governorates g ON g.id=a.governorate_id
 WHERE NOT ST_Contains(a.boundary,p.location) OR NOT ST_Contains(g.boundary,p.location) OR g.administrative_code<>d.region)
 OR (SELECT count(distinct g.id) FROM discoverable_places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON a.governorate_id=g.id)<>27
 THEN RAISE EXCEPTION 'visibility or geography regression'; END IF;
END $$;
COMMIT;
