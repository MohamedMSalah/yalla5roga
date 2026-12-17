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
SELECT to_regclass('review27.final_review') IS NULL AS fresh \gset
\if :fresh
-- Final check at the published map pin across related subcategories.
CREATE TABLE name_parts AS
 SELECT e.k,unnest(t.words) part FROM entities e JOIN tokens t USING(k);
CREATE INDEX ON name_parts(k);
CREATE TABLE near_labels AS
 SELECT DISTINCT r.new_place,q.id possible_peer
 FROM released r JOIN places p ON p.id=r.new_place JOIN places q ON q.id<>p.id
 AND q.location && ST_Expand(p.location,.00075) AND ST_DWithin(p.location::geography,q.location::geography,55)
 JOIN place_categories c ON c.id=p.category_id JOIN place_categories d ON d.id=q.category_id
 LEFT JOIN released peer ON peer.new_place=q.id
 WHERE c.category_group_id=d.category_group_id AND p.category_id<>q.category_id AND
 (EXISTS(SELECT FROM name_parts n WHERE n.k='o:'||r.provider||':'||r.id AND length(n.part)>=5 AND strpos(catalog_fold(q.name),n.part)>0)
 OR EXISTS(SELECT FROM name_parts n WHERE n.k=coalesce('o:'||peer.provider||':'||peer.id,'p:'||q.id) AND length(n.part)>=5 AND strpos(r.label,n.part)>0)
 OR (ST_DWithin(p.location::geography,q.location::geography,10)
 AND ((r.label ~ '[ء-ي]')<>(catalog_fold(q.name) ~ '[ء-ي]'))));
CREATE TABLE final_holds AS
 SELECT new_place,reason FROM (
 SELECT r.new_place,CASE
 WHEN r.label IS NULL OR length(r.label)<3 THEN 'unsupported_name_script'
 WHEN r.token IN ('historic=archaeological_site','historic=ruins','leisure=swimming_pool','leisure=pitch','leisure=playground','natural=beach')
 AND coalesce(r.tags->>'access','') NOT IN ('yes','permissive','public') AND NOT r.tags?'tourism'
 AND NOT r.hours AND r.phone_hash IS NULL AND r.web_hash IS NULL THEN 'visitor_access_unconfirmed'
 WHEN EXISTS(SELECT FROM near_labels x WHERE x.new_place=r.new_place) THEN 'similar_nearby_label'
 ELSE NULL END reason FROM released r WHERE r.new_place IS NOT NULL) c WHERE reason IS NOT NULL;
ALTER TABLE final_holds ADD PRIMARY KEY(new_place);
INSERT INTO place_suppressions(country_id,place_id,reason,policy_version,evidence)
 SELECT c.id,h.new_place,'review27_final_hold',2,jsonb_build_object('reason',h.reason,'revision','review27-v1')
 FROM final_holds h CROSS JOIN countries c WHERE c.iso2='EG';
-- Require both a site-specific domain in source data and a known physical brand anchor.
-- This is never a global brand verification or permission to retrieve site data.
CREATE TABLE site_links AS
WITH possible AS (
 SELECT r.new_place,b.id brand_id,r.pt,d.host
 FROM released r JOIN domains d ON d.host=r.host JOIN brands b ON b.name=d.name AND b.is_active
 JOIN discoverable_places p ON p.id=r.new_place
 WHERE r.brand_id IS NULL AND r.brand IS NULL AND r.label=catalog_fold(b.name) AND length(r.label)>=3
 AND NOT EXISTS(SELECT FROM brand_names n WHERE n.label=r.label AND n.id<>b.id)
 AND EXISTS (SELECT FROM anchor a WHERE a.brand_id=b.id AND a.category_id=r.category AND a.explicit_brand)
 AND NOT EXISTS(SELECT FROM places x WHERE x.brand_id=b.id AND x.location && ST_Expand(r.pt,.0015)
 AND ST_DWithin(x.location::geography,r.pt::geography,120))
)
SELECT p.* FROM possible p WHERE NOT EXISTS (SELECT FROM possible q WHERE p.new_place<>q.new_place AND p.brand_id=q.brand_id AND ST_DWithin(p.pt::geography,q.pt::geography,120));
ALTER TABLE site_links ADD PRIMARY KEY(new_place);
UPDATE places p SET brand_id=l.brand_id,updated_at=now() FROM site_links l WHERE p.id=l.new_place AND p.brand_id IS NULL;
CREATE TABLE final_review AS
 SELECT o.*,CASE WHEN h.reason IS NOT NULL THEN h.reason ELSE o.disposition END final_disposition,
 CASE WHEN h.reason IS NOT NULL THEN 'review' WHEN o.disposition='excluded' THEN 'excluded'
 WHEN o.disposition IN ('created','matched') THEN 'eligible' ELSE 'review' END final_state
 FROM outcomes o LEFT JOIN final_holds h ON h.new_place=coalesce(o.new_place,o.target);
ALTER TABLE final_review ADD PRIMARY KEY(provider,id,occurrence);
CREATE TABLE branch_findings AS
 SELECT a.*,CASE WHEN NOT a.explicit_brand AND EXISTS(SELECT FROM brand_names n WHERE n.label=catalog_fold(a.name) AND n.id<>a.brand_id) THEN 'ambiguous_brand_id'
 ELSE a.evidence END finding FROM branch_audit a;
CREATE TABLE city_links AS SELECT c.aid,(array_agg(m.ref))[1] city_ref,(array_agg(m.kind))[1] kind,
 (array_agg(m.en))[1] en,(array_agg(m.ar))[1] ar
 FROM used_areas c JOIN covered m ON c.parent=m.parent AND ST_Covers(m.geom,c.boundary)
 WHERE m.locality IN ('town','city') AND m.en IS NOT NULL AND m.ar IS NOT NULL GROUP BY c.aid HAVING count(*)=1;
\endif
DO $$ BEGIN
 IF (SELECT count(*) FROM final_review)<>82073
 OR EXISTS(SELECT FROM final_holds h JOIN discoverable_places d ON h.new_place=d.id)
 OR EXISTS(SELECT FROM baseline b JOIN places p ON b.id=p.id WHERE p.brand_id IS DISTINCT FROM b.brand_id)
 OR (SELECT count(*) FROM discoverable_places)<>19408+(SELECT count(*) FROM final_review WHERE final_disposition='created')
 OR (SELECT count(distinct region) FROM final_review WHERE final_disposition='created')<>27
 OR EXISTS(SELECT FROM released r JOIN discoverable_places p ON p.id=r.new_place JOIN places q ON p.id<>q.id AND q.location && ST_Expand(p.location,.0015)
 WHERE ST_DWithin(p.location::geography,q.location::geography,120) AND (p.brand_id=q.brand_id OR catalog_fold(p.name)=catalog_fold(q.name)))
 THEN RAISE EXCEPTION 'Final coverage, link or identity regression'; END IF;
END $$;
COMMIT;
