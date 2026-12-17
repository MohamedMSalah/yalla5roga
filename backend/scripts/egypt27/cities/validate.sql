\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_cities' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=cities,metro,review27,egypt27,public;

DO $$ BEGIN
 IF (SELECT count(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL)<>26
 OR (SELECT count(*) FROM places)<>27034 OR (SELECT count(*) FROM discoverable_places)<>25978
 OR (SELECT count(*) FROM cities.decisions)<>310353 OR (SELECT count(*) FROM cities.area_decisions)<>310353
 OR (SELECT count(*) FROM cities.profiles)<>15636
 OR (SELECT count(*) FROM cities.coverage)<>417
 OR (SELECT count(*) FROM cities.complex_members)<>56
 OR (SELECT count(*) FROM cities.corroboration)<>18
 OR (SELECT count(*) FROM cities.accepted)<>173
 OR (SELECT count(*) FROM brands)<>100
 OR (SELECT count(*) FROM cities.reassessment WHERE status='irrelevant')<>59400
 OR (SELECT count(*) FROM cities.library_evidence l JOIN discoverable_places p ON p.id=l.parent JOIN places q ON q.id=l.pid
 WHERE p.category_id='libraries' AND p.id<>q.id AND ST_DWithin(p.location::geography,q.location::geography,100))<>1
 OR EXISTS(SELECT FROM cities.profiles f WHERE coalesce(length(f.description_ar),0)=0 OR coalesce(length(f.description_en),0)=0)
 OR EXISTS(SELECT FROM cities.complex_members c LEFT JOIN discoverable_places a ON c.child=a.id LEFT JOIN discoverable_places p ON c.parent=p.id
 WHERE a.id IS NULL OR p.id IS NULL OR p.category_id<>'shopping_malls' OR c.child=c.parent OR a.category_id='shopping_malls' OR c.meters>450)
 OR EXISTS(SELECT FROM cities.decisions d LEFT JOIN discoverable_places p ON d.canonical=p.id WHERE
 (d.status='eligible_verified' AND p.id IS NULL) OR (p.id IS NOT NULL AND d.status IN ('irrelevant','prohibited','temporarily_closed','permanently_closed')))
 OR EXISTS(SELECT FROM cities.baseline b LEFT JOIN places p USING(id) LEFT JOIN discoverable_places v ON v.id=b.id
 LEFT JOIN cities.coverage a ON b.area_id=a.aid WHERE p.id IS NULL OR p.name<>b.name OR b.area_id<>p.area_id
 OR NOT ST_Equals(p.location,b.location) OR p.category_id<>b.category_id OR (b.brand_id IS NOT NULL AND b.brand_id IS DISTINCT FROM p.brand_id)
 OR (a.aid IS NULL AND (b.visible<>(v.id IS NOT NULL) OR b.brand_id IS DISTINCT FROM p.brand_id)))
 OR EXISTS(SELECT FROM cities.accepted x LEFT JOIN discoverable_places v ON x.pid=v.id JOIN cities.coverage a USING(aid)
 WHERE v.id IS NULL OR v.area_id<>a.aid OR NOT ST_Contains(a.boundary,v.location) OR NOT ST_Contains(a.parent,v.location)
 OR NOT ST_Contains(a.comparison,v.location) OR NOT EXISTS(SELECT FROM place_sources s WHERE s.place_id=x.pid AND s.source_id=x.provider))
 OR EXISTS(SELECT FROM cities.branch_final b LEFT JOIN discoverable_places p ON b.target=p.id
 WHERE b.verdict IN ('new','match') AND (p.id IS NULL OR p.brand_id IS DISTINCT FROM b.brand_id))
 OR EXISTS(SELECT FROM cities.accepted x GROUP BY provider,source_key HAVING count(*)>1)
 THEN RAISE EXCEPTION 'Catalogue regression'; END IF;
END $$;
SELECT count(*),count(brand_id),md5(string_agg(id::text,',' ORDER BY id)) FROM places;
COMMIT;
