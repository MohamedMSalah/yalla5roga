\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_compact' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port() <> 15469 OR current_user <> 'fixture' THEN RAISE EXCEPTION 'wrong fixture'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
REVOKE ALL ON SCHEMA compact_audit FROM PUBLIC;
CREATE TABLE IF NOT EXISTS compact_audit.observations (
 provider text NOT NULL, id text NOT NULL, region text, category text REFERENCES place_categories(id),
 decision text NOT NULL CHECK(decision IN ('eligible','review','excluded')), reason text, previous text, token text,
 latitude double precision CHECK(latitude BETWEEN -90 AND 90), longitude double precision CHECK(longitude BETWEEN -180 AND 180),
 normalized_name text, brand text, address text, confidence double precision, sha256 text NOT NULL,
 line bigint NOT NULL, release_id text, name text, name_ar text, name_en text, operating_status text,
 classification text NOT NULL, PRIMARY KEY(provider,id)
);
CREATE TEMP TABLE incoming (LIKE compact_audit.observations INCLUDING CONSTRAINTS) ON COMMIT DROP;
\copy incoming FROM '.places-data/national-pilot/compact/observations.csv' CSV HEADER
ALTER TABLE incoming ADD PRIMARY KEY(provider,id);
ANALYZE incoming;
LOCK TABLE compact_audit.observations IN SHARE ROW EXCLUSIVE MODE;
DO $$ BEGIN
 IF (SELECT count(*) FROM incoming)<>625420 OR (SELECT count(*) FROM incoming WHERE decision='eligible')<>38359
 OR EXISTS (SELECT FROM incoming i LEFT JOIN compact_audit.evidence e USING(provider,id)
    WHERE i.decision='eligible' AND (e.id IS NULL OR (i.category,i.sha256,i.line) IS DISTINCT FROM (e.category,e.sha256,e.line)))
 THEN RAISE EXCEPTION 'cohort mismatch'; END IF;
 IF EXISTS (SELECT FROM compact_audit.observations) THEN
  IF EXISTS (SELECT FROM compact_audit.observations o FULL JOIN incoming i USING(provider,id)
    WHERE o.* IS DISTINCT FROM i.*) THEN RAISE EXCEPTION 'changed input requires fresh clone'; END IF;
 ELSE
  INSERT INTO compact_audit.observations SELECT * FROM incoming;
 END IF;
END $$;
CREATE INDEX IF NOT EXISTS observations_category ON compact_audit.observations(classification,decision);
CREATE INDEX IF NOT EXISTS observations_name ON compact_audit.observations(normalized_name) WHERE category IS NOT NULL;
CREATE INDEX IF NOT EXISTS observations_brand ON compact_audit.observations(lower(brand)) WHERE brand IS NOT NULL;
CREATE OR REPLACE VIEW compact_audit.branch_candidates AS
WITH keyed AS (
 SELECT provider,id,category,latitude,longitude,'brand' basis,lower(trim(brand)) AS label
 FROM compact_audit.observations WHERE category IS NOT NULL AND length(trim(brand))>=2
 UNION ALL
 SELECT provider,id,category,latitude,longitude,'name',normalized_name
 FROM compact_audit.observations WHERE category IS NOT NULL AND length(normalized_name)>=2
), groups AS (
 SELECT basis,label,category,count(*) observations FROM keyed
 GROUP BY basis,label,category HAVING count(DISTINCT (round(latitude::numeric,4),round(longitude::numeric,4)))>1
)
SELECT * FROM keyed JOIN groups USING(basis,label,category);
ANALYZE compact_audit.observations;
SELECT decision,count(*),count(category),count(distinct classification) FROM compact_audit.observations GROUP BY decision;
SELECT basis,count(*),count(distinct (label,category)) AS groups FROM compact_audit.branch_candidates GROUP BY basis;
COMMIT;
\copy (SELECT classification,decision,count(*) AS observations FROM compact_audit.observations GROUP BY 1,2 ORDER BY 1,2) TO '.places-data/national-pilot/compact/category-counts.csv' CSV HEADER
