-- psql -X -v ON_ERROR_STOP=1 -f database/04_validate_database.sql
-- Read-only checks against one consistent snapshot of the deployed and seeded catalog.
\set ON_ERROR_STOP on
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
DO $$
DECLARE core_tables integer; histories integer;
BEGIN
 SELECT count(*) INTO core_tables FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='public' AND c.relkind='r' AND c.relname<>'_prisma_migrations' AND NOT EXISTS
 (SELECT FROM pg_depend d WHERE d.objid=c.oid AND d.classid='pg_class'::regclass AND d.deptype='e');
 IF core_tables<>94 THEN RAISE EXCEPTION 'Unexpected V2 application table count (%)',core_tables; END IF;
 SELECT count(*) INTO histories FROM _prisma_migrations;
 IF histories<>1 OR NOT EXISTS (SELECT FROM _prisma_migrations WHERE migration_name='20261202000000_database_v2_initial' AND finished_at IS NOT NULL AND rolled_back_at IS NULL)
 THEN RAISE EXCEPTION 'V2 migration history is incomplete'; END IF;
 IF NOT EXISTS(SELECT FROM pg_extension WHERE extname='postgis') THEN RAISE EXCEPTION 'PostGIS missing'; END IF;
 IF EXISTS (SELECT FROM pg_constraint WHERE connamespace='public'::regnamespace AND NOT convalidated)
 OR EXISTS (SELECT FROM pg_index i JOIN pg_class t ON t.oid=i.indrelid WHERE t.relnamespace='public'::regnamespace AND (NOT i.indisvalid OR NOT i.indisready))
 THEN RAISE EXCEPTION 'Invalid constraint or index'; END IF;
 IF EXISTS (SELECT FROM users u LEFT JOIN user_location_privacy p ON p.user_id=u.id LEFT JOIN user_notification_preferences n ON n.user_id=u.id
  WHERE p.user_id IS NULL OR n.user_id IS NULL) THEN RAISE EXCEPTION 'User defaults missing'; END IF;
 IF EXISTS (SELECT FROM places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id JOIN countries c ON c.id=g.country_id
  WHERE (p.brand_id IS NOT NULL AND NOT EXISTS(SELECT FROM brand_markets m WHERE m.brand_id=p.brand_id AND m.country_id=g.country_id))
  OR ST_X(p.location)<>p.longitude OR ST_Y(p.location)<>p.latitude OR NOT ST_Covers(a.boundary,p.location) OR NOT ST_Covers(g.boundary,p.location)
  OR NOT ST_Covers(c.boundary,p.location)) THEN RAISE EXCEPTION 'Venue geographic integrity failed'; END IF;
 IF EXISTS (SELECT FROM groups g LEFT JOIN group_members m ON (m.group_id,m.user_id)=(g.id,g.owner_id) WHERE m.group_id IS NULL)
 THEN RAISE EXCEPTION 'Group owner missing from roster'; END IF;
 IF EXISTS (SELECT FROM meetup_calculation_participants cp JOIN meetup_participants p ON p.id=cp.participant_id JOIN meetup_calculations c ON c.id=cp.calculation_id WHERE p.meetup_session_id<>c.meetup_session_id)
 OR EXISTS(SELECT FROM meetup_discovery_results d JOIN meetup_discovery_batches b ON b.id=d.batch_id JOIN meetup_recommendations r ON r.id=d.recommendation_id
 WHERE b.search_id<>d.search_id OR b.calculation_id IS DISTINCT FROM r.calculation_id OR r.place_id<>d.place_id)
 THEN RAISE EXCEPTION 'Meetup context mismatch'; END IF;
 IF EXISTS (SELECT FROM place_rating_statistics s FULL JOIN (SELECT place_id,count(*) n,sum(rating) total FROM place_reviews
 WHERE moderation_status='visible' GROUP BY place_id) r USING(place_id) WHERE coalesce(s.rating_count,0)<>coalesce(r.n,0) OR coalesce(s.rating_sum,0)<>coalesce(r.total,0))
 THEN RAISE EXCEPTION 'Review totals differ'; END IF;
 IF NOT EXISTS(SELECT FROM countries WHERE iso2='EG' AND is_active) OR NOT EXISTS(SELECT FROM catalog_state WHERE catalog_key='places')
 THEN RAISE EXCEPTION 'Egypt reference data or catalog generation missing'; END IF;
END $$;
SELECT (SELECT count(*) FROM users) AS user_count, (SELECT count(*) FROM countries) AS countries,
 (SELECT count(*) FROM governorates) AS governorates, (SELECT count(*) FROM areas) AS areas,
 (SELECT count(*) FROM places) AS places,(SELECT count(*) FROM discoverable_places) AS discoverable_places,
 (SELECT count(*) FROM place_import_candidates) AS staged_candidates,(SELECT count(*) FROM place_sources) AS source_identities;
SELECT current_setting('server_version') AS postgres_version, postgis_lib_version() AS postgis_version;
EXPLAIN (ANALYZE, BUFFERS) SELECT p.id FROM discoverable_places p
 WHERE p.area_id=(SELECT id FROM areas ORDER BY id LIMIT 1) AND p.category_id=(SELECT id FROM place_categories ORDER BY id LIMIT 1) LIMIT 10;
EXPLAIN (ANALYZE, BUFFERS) SELECT id FROM places WHERE location && ST_MakeEnvelope(31.1,29.9,31.4,30.2,4326) LIMIT 50;
EXPLAIN (ANALYZE, BUFFERS) SELECT id FROM places WHERE location && ST_MakeEnvelope(31.230,30.043,31.238,30.050,4326) LIMIT 50;
EXPLAIN (ANALYZE, BUFFERS) SELECT id FROM notification_events WHERE status='pending' AND next_attempt_at<=now() ORDER BY next_attempt_at LIMIT 25;
ROLLBACK;
