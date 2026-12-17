\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;
SELECT to_regclass('cities.profiles') IS NULL AS fresh \gset
\if :fresh
-- Attribute texts are composed only from the checkpoint's public labels.
CREATE TABLE cities.profiles AS
WITH labels AS (
 SELECT p.id,p.area_id,c.region,p.name,p.category_id,p.brand_id,p.address,p.name_ar,p.name_en,p.description prior_description,
 p.operational_status,p.last_verified_at,cm.parent,
 coalesce(p.name_ar,p.name) ar,coalesce(p.name_en,p.name) en,
 concat_ws('، ',coalesce(m.name_ar,m.name),c.name_ar,nullif(g.name_ar,c.name_ar)) loc_ar,
 concat_ws(', ',coalesce(m.name_en,m.name),c.name_en,nullif(g.name_en,c.name_en)) loc_en,
 t.name_ar cat_ar,t.name_en cat_en,
 CASE WHEN ST_Contains(c.comparison,p.location) THEN 'both_layers' ELSE 'administrative_only' END geography,
 CASE WHEN u.id IS NOT NULL THEN 'locator_checked' WHEN b.target IS NOT NULL THEN 'locator_extract'
 WHEN p.brand_id IS NOT NULL THEN 'prior_link' END brand_evidence,
 CASE WHEN k.pid IS NOT NULL THEN 'cross_source' WHEN b.target IS NOT NULL THEN 'locator_extract'
 WHEN x.pid IS NOT NULL THEN 'provider_and_contacts' ELSE 'prior_catalogue' END identity_evidence,
 CASE WHEN x.pid IS NOT NULL THEN x.provider END added_by
 FROM places p JOIN discoverable_places v ON p.id=v.id JOIN cities.coverage c ON c.aid=p.area_id
 JOIN areas a ON a.id=p.area_id JOIN governorates g ON a.governorate_id=g.id
 JOIN place_categories t ON t.id=p.category_id LEFT JOIN cities.complex_members cm ON cm.child=p.id LEFT JOIN places m ON m.id=cm.parent
 LEFT JOIN cities.units u ON u.id=p.id LEFT JOIN cities.accepted x ON x.pid=p.id
 LEFT JOIN cities.branch_final b ON b.target=p.id AND b.verdict IN ('new','match')
 LEFT JOIN (SELECT DISTINCT pid FROM cities.corroboration WHERE basis<>'same_locator') k ON k.pid=p.id)
SELECT l.*,
 CASE category_id
 WHEN 'cafes' THEN ar||' مقهى في '||loc_ar||'.'
 WHEN 'restaurants' THEN 'لتناول وجبة في '||loc_ar||'، يمكنك زيارة مطعم '||ar||'.'
 WHEN 'fast_food' THEN ar||' للوجبات السريعة في '||loc_ar||'.'
 WHEN 'dessert_shops' THEN 'للحلويات في '||loc_ar||'، ستجد '||ar||'.'
 WHEN 'sports_centers' THEN ar||' وجهة لممارسة الرياضة في '||loc_ar||'.'
 WHEN 'museums' THEN 'يمكنك زيارة '||ar||' للتجول بين المعروضات في '||loc_ar||'.'
 WHEN 'cinemas' THEN 'شاهد فيلمًا في '||ar||' في '||loc_ar||'.'
 WHEN 'shopping_malls' THEN ar||' وجهة للتسوق في '||loc_ar||'.'
 WHEN 'bakeries' THEN ar||' للمخبوزات في '||loc_ar||'.'
 ELSE ar||' — '||cat_ar||' في '||loc_ar||'.' END description_ar,
 CASE category_id
 WHEN 'cafes' THEN en||' is a café in '||loc_en||'.'
 WHEN 'restaurants' THEN 'For a meal in '||loc_en||', visit '||en||'.'
 WHEN 'fast_food' THEN en||' serves fast food in '||loc_en||'.'
 WHEN 'dessert_shops' THEN 'Find desserts at '||en||' in '||loc_en||'.'
 WHEN 'sports_centers' THEN en||' is a sports venue in '||loc_en||'.'
 WHEN 'museums' THEN 'Explore the exhibits at '||en||' in '||loc_en||'.'
 WHEN 'cinemas' THEN 'See a film at '||en||' in '||loc_en||'.'
 WHEN 'shopping_malls' THEN 'Browse the shops at '||en||' in '||loc_en||'.'
 WHEN 'bakeries' THEN 'Find baked goods at '||en||' in '||loc_en||'.'
 ELSE en||' — '||cat_en||' in '||loc_en||'.' END description_en
FROM labels l;
ALTER TABLE cities.profiles ADD PRIMARY KEY(id);
-- Only supply public copy for the reviewed additions. Avoid a nationwide revision burst.
UPDATE places p SET description=CASE WHEN p.name~'[ء-ي]' THEN f.description_ar ELSE f.description_en END,updated_at=now()
FROM cities.profiles f WHERE p.id=f.id AND p.description IS NULL AND
 (f.added_by IS NOT NULL OR p.id IN (SELECT id FROM cities.units UNION SELECT pid FROM metro.destinations));
CREATE TABLE cities.decisions AS
SELECT 'overture' provider,r.source_key,r.region,r.pt,r.category,r.linked,coalesce(x.pid,k.pid,r.linked) canonical,
 CASE WHEN x.pid IS NOT NULL THEN 'eligible_verified'
 WHEN k.pid IS NOT NULL THEN 'duplicate_observation'
 WHEN u.disposition IN ('temporarily_closed','permanently_closed','irrelevant','prohibited') THEN u.disposition
 WHEN d.id IS NOT NULL THEN 'duplicate_observation'
 WHEN v.id IS NOT NULL THEN 'eligible_verified'
 WHEN r.category IS NULL THEN 'insufficient_evidence' ELSE 'requires_verification' END status,
 coalesce(k.basis,s.gate,u.disposition) reason,f.confidence provider_confidence
FROM cities.review r JOIN cities.facts f USING(source_key) JOIN cities.policy u USING(source_key)
LEFT JOIN cities.accepted x USING(source_key) LEFT JOIN cities.corroboration k USING(source_key)
LEFT JOIN cities.screen s USING(source_key) LEFT JOIN cities.duplicates d ON d.id=r.linked
LEFT JOIN discoverable_places v ON v.id=r.linked
UNION ALL
SELECT 'osm',o.source_key,o.region,o.pt,o.category,o.linked,coalesce(k.pid,o.linked),
 CASE WHEN k.pid IS NOT NULL THEN 'duplicate_observation'
 WHEN o.disposition='prohibited' THEN 'prohibited' WHEN o.disposition='infrastructure' THEN 'irrelevant'
 WHEN v.id IS NOT NULL THEN 'eligible_verified'
 WHEN o.category IS NULL THEN 'insufficient_evidence' ELSE 'requires_verification' END,
 coalesce(k.basis,o.disposition),NULL
FROM cities.osm_review o LEFT JOIN cities.corroboration k USING(source_key) LEFT JOIN discoverable_places v ON v.id=o.linked
UNION ALL
SELECT 'alltheplaces',b.key,b.region,b.pt,b.category,CASE WHEN b.verdict='match' THEN b.target END,
 CASE WHEN b.verdict IN ('new','match') THEN b.target END,
 CASE b.verdict WHEN 'new' THEN 'eligible_verified' WHEN 'match' THEN 'duplicate_observation' ELSE 'requires_verification' END,b.verdict,NULL
FROM cities.branch_final b WHERE b.region IN ('EG-C','EG-GZ','EG-ALX');
CREATE INDEX ON cities.decisions USING gist(pt);
CREATE INDEX ON cities.decisions(provider,source_key);
CREATE TABLE cities.area_decisions AS
SELECT d.provider,d.source_key,d.region,d.status,d.reason,CASE WHEN count(a.aid)=1 THEN min(a.aid::text)::uuid END aid
FROM cities.decisions d LEFT JOIN cities.coverage a ON d.region=a.region AND ST_Contains(a.boundary,d.pt)
GROUP BY d.provider,d.source_key,d.region,d.status,d.reason;
CREATE INDEX ON cities.area_decisions(aid);
\endif
SELECT count(*),count(description_ar),count(description_en) FROM cities.profiles;
COMMIT;
