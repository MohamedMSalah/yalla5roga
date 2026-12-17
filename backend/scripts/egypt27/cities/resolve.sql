\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;
SELECT to_regclass('cities.resolution') IS NULL AS fresh \gset
\if :fresh
CREATE TABLE cities.branch_matches AS
WITH src AS (
 SELECT x.*,ARRAY_REMOVE(ARRAY[catalog_fold(title),catalog_fold(brand),catalog_fold(ar),catalog_fold(en),
 CASE spider WHEN 'mcdonalds_eg' THEN 'ماكدونالدز' WHEN 'starbucks_mena' THEN 'ستاربكس' WHEN 'burger_king_eg' THEN 'برجر كينج'
 WHEN 'costa_coffee' THEN 'كوستا' WHEN 'dominos_pizza_eg' THEN 'دومينوز' END],NULL) names FROM cities.brand_input x)
SELECT s.key,i.id,i.visible,i.category_id,i.brand_id,
 round(ST_Distance(i.location::geography,s.pt::geography)) meters,
 i.brand_id=s.brand_id brand_match,
 i.aliases&&s.names alias_match,coalesce(i.addr=catalog_fold(s.address) AND length(i.addr)>10,false) address_match,
 i.area_id=s.aid same_area,i.brand_id IS NOT NULL AND i.brand_id<>s.brand_id conflicting_brand
FROM src s JOIN cities.indexed i ON i.location && ST_Expand(s.pt,.003)
WHERE ST_DWithin(i.location::geography,s.pt::geography,240)
 AND (i.brand_id=s.brand_id OR i.aliases&&s.names OR EXISTS(SELECT FROM unnest(s.names) n
 WHERE length(n)>=4 AND (strpos(i.label,n)>0 OR similarity(i.label,n)>.58)))
 AND (i.category_id IN ('cafes','coffee_shops','restaurants','fast_food','bakeries','dessert_shops','ice_cream')
 OR i.brand_id=s.brand_id);
CREATE TABLE cities.resolution AS
WITH stats AS (SELECT key,count(*) peers,min(id::text)::uuid pid,
 bool_and(visible AND NOT conflicting_brand AND same_area AND
 ((brand_match AND meters<=55) OR (alias_match AND meters<=28) OR (address_match AND meters<=85))) accepted
 FROM cities.branch_matches GROUP BY 1),
 judged AS (
 SELECT s.*,m.pid,CASE
 WHEN s.region IS NULL OR s.region NOT IN ('EG-C','EG-GZ','EG-ALX') THEN 'outside'
 WHEN s.n<>1 OR s.country IS DISTINCT FROM 'EG' THEN 'geography'
 WHEN s.host IS NULL OR s.ref IS NULL OR s.repeats<>1 OR s.brand_id IS NULL OR s.spider NOT IN
 ('starbucks_mena','mcdonalds_eg','burger_king_eg','paul_arabia','costa_coffee','dominos_pizza_eg') THEN 'evidence'
 WHEN coalesce(length(trim(s.address)),0)<6 OR s.address~*'airport|مطار|airside|terminal|army|military' THEN 'access'
 WHEN EXISTS(SELECT FROM cities.brand_input y WHERE y.key<>s.key AND y.qid=s.qid AND
 (ST_DWithin(y.pt::geography,s.pt::geography,125) OR catalog_fold(y.address)=catalog_fold(s.address))) THEN 'branch_collision'
 WHEN m.peers=1 AND m.accepted THEN 'match'
 WHEN m.peers>0 THEN 'identity'
 WHEN EXISTS(SELECT FROM cities.indexed i WHERE i.location && ST_Expand(s.pt,.0004)
 AND i.category_id=s.category AND ST_DWithin(i.location::geography,s.pt::geography,20)) THEN 'colocated'
 WHEN EXISTS(SELECT FROM cities.indexed i WHERE i.brand_id=s.brand_id AND i.addr=catalog_fold(s.address)) THEN 'possible_move'
 ELSE 'new' END basis FROM cities.brand_input s LEFT JOIN stats m USING(key))
SELECT j.*,CASE WHEN basis='new' THEN md5('atp-eg:'||key)::uuid WHEN basis='match' THEN pid END target FROM judged j;
CREATE UNIQUE INDEX ON cities.resolution(target);
-- Correct taxonomy collisions such as salad bar, juice bar and Latin letters with diacritics.
UPDATE cities.review r SET reason=CASE WHEN r.linked IS NOT NULL THEN 'linked' ELSE 'prior_review' END
FROM cities.facts f WHERE r.source_key=f.source_key AND r.reason='prohibited'
 AND (f.token IN ('salad_bar','smoothie_juice_bar') OR f.name='Bānūrāmā Sittat Uktūbar')
 AND f.name !~* 'شيشه|شيشة|(^| )(shisha|alcohol|wine|pub|hookah|nightclub)( |$)';
CREATE TABLE cities.holds AS SELECT r.linked id,r.source_key,r.reason,f.name,f.token
 FROM cities.review r JOIN cities.facts f USING(source_key) JOIN discoverable_places p ON p.id=r.linked
 JOIN areas a ON p.area_id=a.id JOIN governorates g ON a.governorate_id=g.id AND g.administrative_code=f.region
 WHERE r.reason IN ('prohibited','irrelevant');
ALTER TABLE cities.holds ADD PRIMARY KEY(id);
CREATE TABLE cities.proposed AS
SELECT x.*,md5('dec-ov:'||x.source_key)::uuid pid FROM cities.screen x
WHERE gate='pass' AND category NOT IN ('art_galleries','arcades') AND
 name !~* '(تصميم|للديكور|^بن |^البن |^قصر |^الصفا والمروة|smoke|puff|Feteeret Dina|^Gad |^Crave$|lodge|el moez street|the pool house|^Tipsy|^The White Owl|^Coex|^Karma|^Taqa Shop|^Lord Itchy|^Pigalle|^Farida Coffee|^La Vida|^Trianon|^La Poire|^McDonald|^8 Otto|^Brew & Chew|^Wiggly Jungle|^Bocca|^Escape|^Les Amis|^El Dawar|^Khan El Moez|^Magic Planet|^Cactus|^Antar Grill)'
 AND NOT EXISTS(SELECT FROM cities.resolution u WHERE u.target IS NOT NULL AND ST_DWithin(u.pt::geography,x.pt::geography,60)
 AND (x.category=u.category OR x.qid=u.qid))
 AND NOT EXISTS(SELECT FROM cities.indexed p WHERE p.label=x.label AND p.addr=x.addr)
 AND NOT EXISTS(SELECT FROM cities.review t WHERE t.source_key<>x.source_key AND t.label=x.label AND t.addr=x.addr);
\endif
SELECT basis,count(*) FROM cities.resolution GROUP BY 1;
SELECT count(*) FROM cities.proposed;
COMMIT;
