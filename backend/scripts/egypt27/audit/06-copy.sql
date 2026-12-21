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

SELECT to_regclass('audit27.copy') IS NULL AS fresh \gset
\if :fresh
CREATE TABLE audit27.copy AS
WITH labels AS (
 SELECT p.id,p.category_id,coalesce(nullif(trim(p.name_ar),''),p.name) ar,coalesce(nullif(trim(p.name_en),''),p.name) en,
 concat_ws('، ',a.name_ar,nullif(g.name_ar,a.name_ar)) loc_ar,
 concat_ws(', ',a.name_en,nullif(g.name_en,a.name_en)) loc_en,t.name_ar cat_ar,t.name_en cat_en
 FROM places p JOIN discoverable_places v ON p.id=v.id JOIN areas a ON a.id=p.area_id JOIN governorates g ON a.governorate_id=g.id
 JOIN place_categories t ON t.id=p.category_id WHERE trim(p.name)<>'' AND a.name_ar~'[ء-ي]' AND a.name_en~'[A-Za-z]')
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

ALTER TABLE audit27.copy ADD PRIMARY KEY(id);
UPDATE places p SET description_ar=f.description_ar,description_en=f.description_en,
 description=coalesce(nullif(btrim(p.description),''),CASE WHEN p.name~'[ء-ي]' THEN f.description_ar ELSE f.description_en END),updated_at=now()
FROM audit27.copy f WHERE p.id=f.id AND p.description_ar IS NULL AND p.description_en IS NULL
AND f.description_ar~'[ء-ي]' AND f.description_en~'[A-Za-z]' AND length(f.description_ar)<600 AND length(f.description_en)<600;
\endif
SELECT count(description_ar),count(description_en),count(description) FROM places;
COMMIT;
ANALYZE places;
