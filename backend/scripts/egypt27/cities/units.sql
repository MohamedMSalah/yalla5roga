\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;
SELECT to_regclass('cities.units') IS NULL AS fresh \gset
\if :fresh
-- The locator is only a verification reference. All imported address data come from
-- existing open records. Keep cross-boundary and competing Sheikh Zayed claims pending.
CREATE TABLE cities.units AS
SELECT p.id,c.region,r.source_key,f.address,p.area_id,s.id hold,s.evidence prior_hold,
 'https://order.simondsbakery.com/en/branches' locator,'2026-12-18'::date checked_on,
 md5('domain:simondsbakery.com')::uuid brand_id
FROM (VALUES ('b85742da-76f6-5e17-9da6-04b340b80374'::uuid,'29 Sherif Basha'),
 ('bab211b4-fd52-5aa8-9572-b962c1e950d5','Maadi City Center'),
 ('bf2202a2-c683-5b5d-8a50-c3abc6d311d1','98 Elnil ST')) x(id,address)
JOIN places p ON p.id=x.id AND p.address=x.address
JOIN cities.review r ON r.linked=p.id
JOIN cities.facts f ON f.source_key=r.source_key AND f.address=x.address
JOIN cities.coverage c ON c.aid=p.area_id AND c.region=r.region
LEFT JOIN place_suppressions s ON s.place_id=p.id AND s.is_active
WHERE (s.id IS NULL OR (s.reason='mixed_or_ambiguous' AND s.evidence->>'scope'='pilot_only'))
 AND f.host IN ('simonds1898.com','order.simondsbakery.com') AND p.brand_id IS NULL AND p.name LIKE 'Simonds%'
 AND f.phone_hash IS NOT NULL AND f.confidence>=.77 AND f.extra='[]' AND f.operating IS NULL
 AND ST_Contains(c.parent,p.location) AND ST_Contains(c.comparison,p.location) AND ST_Contains(c.boundary,p.location)
 AND ST_DWithin(p.location::geography,r.pt::geography,20)
 AND NOT EXISTS(SELECT FROM places q WHERE q.id<>p.id AND q.name~*'simonds|سيموند' AND ST_DWithin(q.location::geography,p.location::geography,180));
ALTER TABLE cities.units ADD PRIMARY KEY(id);
INSERT INTO brands(id,name,name_en,normalized_name,identity_key,verification_status,website)
 VALUES(md5('domain:simondsbakery.com')::uuid,'Simonds','Simonds','simonds','domain:simondsbakery.com','unverified','https://order.simondsbakery.com/');
INSERT INTO brand_markets(brand_id,country_id,name_en) SELECT md5('domain:simondsbakery.com')::uuid,id,'Simonds' FROM countries WHERE iso2='EG';
UPDATE places p SET brand_id=u.brand_id,updated_at=now() FROM cities.units u WHERE u.id=p.id;
UPDATE place_suppressions s SET is_active=false FROM cities.units u WHERE s.id=u.hold;
DO $$ BEGIN IF (SELECT count(*) FROM cities.units u JOIN discoverable_places v ON v.id=u.id AND v.brand_id=u.brand_id)<>3 OR
 (SELECT count(hold) FROM cities.units)<>2 THEN RAISE EXCEPTION 'Branch evidence changed'; END IF; END $$;
-- Extra structured types that are missed by matching individual words.
CREATE TABLE cities.policy AS SELECT r.source_key,r.reason original,CASE
 WHEN f.token IN ('adult_entertainment_venue','strip_club','night_club','gastropub','brewery') THEN 'prohibited'
 WHEN f.token IN ('dance_club','nightlife_venue') THEN 'nightlife_conflict'
 WHEN f.token IN ('restaurant_equipment_and_supply','agricultural_service','agricultural_cooperative','restaurant_wholesale','coffee_and_tea_supplies','fitness_exercise_store','mobile_home_park','warehouse_club_store','public_utility','discount_store','public_restroom','publisher') THEN 'irrelevant'
 ELSE r.reason END disposition FROM cities.review r JOIN cities.facts f USING(source_key);
ALTER TABLE cities.policy ADD PRIMARY KEY(source_key);
\endif
COMMIT;
