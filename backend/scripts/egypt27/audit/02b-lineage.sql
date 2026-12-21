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
SELECT to_regclass('audit27.fixed') IS NULL AS fresh \gset
\if :fresh
-- ATP already supplies a composite spider:ref; object_type is not part of that key.
UPDATE attribution SET ref=substr(ref,8) WHERE provider='alltheplaces' AND ref LIKE 'branch:%';
UPDATE ledger l SET pid=a.pid,brand_id=a.brand_id,visible=a.visible,actual=a.actual,preexisting=a.preexisting,
 reason=CASE WHEN l.created=a.pid THEN 'created' ELSE 'duplicate' END,
 disposition=CASE WHEN l.created=a.pid THEN 'created' ELSE 'duplicate' END
FROM attribution a WHERE l.provider='alltheplaces' AND a.provider=l.provider AND l.ref=a.ref;
-- Rank actual acquisition chronology, not snapshot ownership.
CREATE TABLE fixed AS SELECT row_id,row_number() OVER(PARTITION BY provider,ref ORDER BY seq,occurrence,batch) first_rank
 FROM ledger WHERE provider IN ('osm','overture') AND seq<=3;
UPDATE ledger l SET first_seen=f.first_rank FROM fixed f WHERE f.row_id=l.row_id AND l.first_seen<>f.first_rank;
DO $$ BEGIN IF (SELECT count(*) FROM ledger WHERE seq=3 AND eligible AND visible)<>14414 OR
 (SELECT count(*) FROM ledger WHERE seq=3 AND eligible AND reason='created')<>173 OR
 EXISTS(SELECT FROM cities.decisions d JOIN ledger l ON l.provider=d.provider AND l.ref=d.source_key AND l.seq=3 WHERE d.canonical IS DISTINCT FROM l.pid)
 OR (SELECT count(*) FROM ledger WHERE first_seen=1)<>646181 THEN RAISE EXCEPTION 'lineage error'; END IF; END $$;
\endif
COMMIT;
