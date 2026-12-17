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
SELECT to_regclass('review27.extra') IS NULL AS fresh \gset
\if :fresh
CREATE TABLE extra(provider text,id text,line bigint,tags jsonb,basic text,primary_tag text,alt jsonb,aliases jsonb,host text,country text,wikidata text,brand_qid text,hours bool,social bool,PRIMARY KEY(provider,id));
\copy extra FROM '.places-data/egypt27/review/osm.csv' CSV
\copy extra FROM '.places-data/egypt27/review/supplement.csv' CSV
\copy extra FROM '.places-data/egypt27/review/overture.csv' CSV
DO $$ BEGIN
 IF (SELECT count(*) FROM work JOIN extra USING(provider,id,line))<>101351 THEN RAISE EXCEPTION 'Archive mismatch'; END IF;
END $$;
ANALYZE extra;
\endif
COMMIT;
