\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_final' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port() <> 15469 OR current_user <> 'fixture' THEN RAISE EXCEPTION 'wrong fixture'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=egypt27,public;
SELECT pg_advisory_xact_lock(271216);
-- Refresh cardinality estimates after bulk writes. Keep the existing GiST and trigram indexes.
ANALYZE places,place_vibes,place_sources,areas,place_suppressions;
COMMIT;
