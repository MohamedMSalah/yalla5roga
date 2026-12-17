\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE n integer; results integer; t timestamptz; sample integer; timings double precision[]; mb bigint;
BEGIN
 IF current_database()<>'yalla_test_compact' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1' THEN RAISE EXCEPTION 'isolated fixture only'; END IF;
 FOREACH n IN ARRAY ARRAY[10000,50000,100000,300000] LOOP
  CREATE TEMP TABLE sample_places ON COMMIT DROP AS
  SELECT i id,ST_SetSRID(ST_MakePoint(31.236+((i*1777)%10007-5003)/100000.0,30.044+((i*1721)%10009-5004)/100000.0),4326) location
  FROM generate_series(1,n) i;
  CREATE INDEX sample_gist ON sample_places USING gist(location);
  ANALYZE sample_places;
  SELECT pg_total_relation_size('pg_temp.sample_places') INTO mb;
  timings:='{}';
  FOR sample IN 1..5 LOOP
    t:=clock_timestamp();
    SELECT count(*) INTO results FROM (
      SELECT id FROM sample_places, (SELECT ST_SetSRID(ST_MakePoint(31.236,30.044),4326) pt) x
      WHERE location && ST_Expand(pt,0.0625) AND ST_DWithin(location::geography,pt::geography,5000)
      ORDER BY ST_Distance(location::geography,pt::geography),id LIMIT 5001
    ) d;
    timings:=array_append(timings,round(extract(epoch from clock_timestamp()-t)*1000,2)::float8);
  END LOOP;
  RAISE NOTICE 'total % retained plus sentinel % storage % times_ms %',n,results,mb,timings;
  DROP TABLE pg_temp.sample_places;
 END LOOP;
END $$;
ROLLBACK;
