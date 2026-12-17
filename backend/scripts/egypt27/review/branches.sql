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
SELECT to_regclass('review27.branch_audit') IS NULL AS fresh \gset
\if :fresh
-- Restrict domain evidence to reviewed labels in the pinned venue feeds.
-- A URL in a feed is corroboration, not proof the brand controls the domain.
CREATE TABLE domains AS SELECT split_part(s,'|',1) name,unnest(string_to_array(split_part(s,'|',2),',')) host
FROM unnest(string_to_array($labels$McDonald's|mcdonalds.eg,mcdonaldsegypt.com
Cook Door|cookdoor.com.eg
Starbucks|locations.starbucks.eg,mena.starbucks.com,starbucks.com
Coffeeshop Company|coffeeshopcompany.com
Beano's Cafe|beanoscafe.com
KFC|egypt.kfc.me,kfc-arabia.com
Pizza Hut|egypt.pizzahut.me,pizzahut-me.com,pizzahut.com.eg
Cinnabon|cinnabon-egypt.com,cinnabon.com,cinnabonegypt.com
Dunkin'|dunkindonutseg.com
Heart Attack|heartattackeg.com
Costa Coffee|costa.co.uk,costacoffee.com
Baskin-Robbins|baskinrobbins.com,baskinrobbinsmea.com
NOLA Cupcakes|nolabakery.com
Cold Stone Creamery|coldstonecreamery.com
Mince|minceburgers.com
Papa John's Pizza|papajohnsegypt.com
Coffee Lab|coffeelabeg.com
Wafflicious|wafflicious.com
Subway|subway-eg.com,subwayarabia.com
Patchi|patchi.com
Casper & Gambini's|casperandgambinis.com
Burger King|egypt.burgerking.delivery,egypt.burgerking.me
Gold's Gym|goldsgym.com,goldsgymegypt.com
House of Cocoa|houseofcocoa.net
Bazooka Fried Chicken|bazookaegy.com
Domino's Pizza|dominos.com.eg
Maharaja|maharaja-eg.com
Mandarine Koueider|mandarine-koueider.com
Fuddruckers|fuddruckers.com
Four Winters|fourwinters.co
Crave|craveegypt.com
Pizza Queen|pizzaqueen.com.eg
Second Cup|mysecondcup.com
Taiyaki|taiyakiegypt.com
Tamara Lebanese Bistro|tamara-bistro.com
Ruby Tuesday|rubytuesday.com
Aroma Lounge|aroma-lounge.com
Talaat Patisserie|talaatpatisserie.com
Butcher's Burger|orderbutchersburger.com
Classique Patisserie|classiquepatisserie.com
Balance Gym|balanceegypt.com$labels$,E'\n')) s;
ALTER TABLE domains ADD PRIMARY KEY(host);
CREATE TABLE brand_names AS SELECT DISTINCT b.id,catalog_fold(n) label FROM brands b
 LEFT JOIN brand_aliases a ON b.id=a.brand_id CROSS JOIN LATERAL unnest(ARRAY[b.name,b.name_en,b.name_ar,a.name,
 CASE b.name WHEN 'Costa Coffee' THEN 'Costa' WHEN 'Dunkin''' THEN 'Dunkin'' Donuts' WHEN 'McDonald''s' THEN 'ماكدونالدز' END]) n
 WHERE b.is_active AND length(catalog_fold(n))>=3;
CREATE INDEX ON brand_names(label);
CREATE TABLE anchor AS
 SELECT p.brand_id,b.name,p.id,p.location,p.category_id,k.category_group_id,w.host,w.brand_qid,w.phone_hash,
 w.brand IS NOT NULL AND EXISTS(SELECT FROM brand_names n WHERE n.id=b.id AND n.label=catalog_fold(w.brand)) explicit_brand,
 EXISTS(SELECT FROM domains d WHERE d.name=b.name AND d.host=w.host) domain_match
 FROM baseline p JOIN brands b ON b.id=p.brand_id JOIN place_categories k ON k.id=p.category_id LEFT JOIN assessed w ON w.original_place=p.id;
CREATE INDEX ON anchor(brand_id);
CREATE INDEX ON anchor(phone_hash);
CREATE TABLE branch_audit AS
WITH tested AS (
 SELECT a.*,r.assessment original_basis,
 EXISTS(SELECT FROM anchor q WHERE q.id<>a.id AND q.brand_id=a.brand_id AND ST_DWithin(q.location::geography,a.location::geography,120)) nearby_peer,
 EXISTS(SELECT FROM anchor q WHERE q.id<>a.id AND q.brand_id=a.brand_id AND q.category_group_id=a.category_group_id
 AND (q.explicit_brand OR q.domain_match) AND NOT ST_DWithin(q.location::geography,a.location::geography,120)) group_support,
 EXISTS(SELECT FROM anchor q WHERE q.id<>a.id AND q.brand_id=a.brand_id AND q.explicit_brand AND a.phone_hash=q.phone_hash
 AND NOT EXISTS(SELECT FROM anchor f WHERE f.phone_hash=a.phone_hash AND f.brand_id<>a.brand_id)) shared_number
 FROM anchor a LEFT JOIN brand_review r ON r.place_id=a.id
)
SELECT *,CASE WHEN nearby_peer THEN 'nearby_peer_review'
 WHEN explicit_brand AND group_support THEN 'explicit_brand'
 WHEN domain_match AND group_support THEN 'domain_and_group'
 WHEN shared_number AND group_support THEN 'phone_and_group'
 ELSE 'insufficient_evidence' END evidence FROM tested;
ALTER TABLE branch_audit ADD PRIMARY KEY(id);
CREATE TABLE proposed_branches AS
WITH candidate AS (
 SELECT d.new_place,d.pt,a.brand_id,d.brand_qid,d.brand,a.name,
 bool_or(a.brand_qid=d.brand_qid) same_qid,
 bool_or(a.explicit_brand AND a.category_id=d.category) same_category
 FROM approved d JOIN brand_names n ON n.label=catalog_fold(d.brand)
 JOIN anchor a ON a.brand_id=n.id JOIN place_categories k ON k.id=d.category AND a.category_group_id=k.category_group_id
 WHERE d.new_place IS NOT NULL AND d.brand IS NOT NULL AND (a.explicit_brand OR a.domain_match)
 AND NOT EXISTS (SELECT FROM brand_names t WHERE t.label=n.label AND t.id<>n.id)
 GROUP BY d.new_place,d.pt,a.brand_id,d.brand_qid,d.brand,a.name
)
SELECT c.*,CASE WHEN EXISTS(SELECT FROM anchor p WHERE p.brand_id=c.brand_id AND ST_DWithin(p.location::geography,c.pt::geography,120))
 OR EXISTS(SELECT FROM candidate p WHERE c.new_place<>p.new_place AND p.brand_id=c.brand_id AND ST_DWithin(p.pt::geography,c.pt::geography,120))
 THEN 'close_peer' WHEN c.same_qid THEN 'source_identifier' WHEN c.same_category THEN 'source_brand_and_category'
 ELSE 'insufficient_evidence' END evidence FROM candidate c;
ALTER TABLE proposed_branches ADD PRIMARY KEY(new_place);
\endif
COMMIT;
