-- Run with psql on yalla5roga_database_v2. Optionally set -v selected_brand=<UUID>.
\set ON_ERROR_STOP on
\if :{?selected_brand}
\else
  \set selected_brand '00000000-0000-0000-0000-000000000000'
\endif
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

-- All brands and total brands.
SELECT id,name,name_ar,name_en,verification_status,is_active
FROM public.brands ORDER BY name,id;
SELECT count(*) AS total_brands FROM public.brands;

-- Physical branch membership, including destinations currently withheld.
SELECT count(*) AS total_physical_branches,
       count(d.id) AS discoverable_branches,
       count(*)-count(d.id) AS withheld_branches
FROM public.branches br
LEFT JOIN public.discoverable_places d ON d.id=br.place_id;

-- Per-brand branch count, including brands with zero branches.
SELECT b.id,b.name,count(br.id) AS branch_count
FROM public.brands b LEFT JOIN public.branches br ON br.brand_id=b.id
GROUP BY b.id ORDER BY branch_count DESC,b.name,b.id;

-- Per-brand count and geographic spread across canonical governorates.
SELECT b.id,b.name,count(br.id) AS branch_count,
       count(DISTINCT a.governorate_id) AS governorate_count
FROM public.brands b LEFT JOIN public.branches br ON br.brand_id=b.id
LEFT JOIN public.places p ON p.id=br.place_id
LEFT JOIN public.areas a ON a.id=p.area_id
GROUP BY b.id ORDER BY branch_count DESC,b.name,b.id;

-- Destinations for one selected brand. place_id is the public selection key.
SELECT br.id AS membership_id,br.place_id,b.name AS brand_name,
       p.name AS place_name,p.branch_name,p.address,p.latitude,p.longitude,
       g.id AS governorate_id,g.name_en AS governorate,d.id IS NOT NULL AS discoverable,
       br.created_at,br.updated_at
FROM public.branches br
JOIN public.brands b ON b.id=br.brand_id
JOIN public.places p ON p.id=br.place_id
JOIN public.areas a ON a.id=p.area_id
JOIN public.governorates g ON g.id=a.governorate_id
LEFT JOIN public.discoverable_places d ON d.id=p.id
WHERE br.brand_id=:'selected_brand'::uuid
ORDER BY g.name_en,p.name,p.id;

-- Canonical and discoverable counts by relationship.
SELECT br.id IS NOT NULL AS branded,count(*) AS canonical,
       count(d.id) AS discoverable
FROM public.places p
LEFT JOIN public.branches br ON br.place_id=p.id
LEFT JOIN public.discoverable_places d ON d.id=p.id
GROUP BY 1 ORDER BY 1;

-- Branded places. Use WHERE br.id IS NULL for the independent place inventory.
SELECT p.id,p.name,br.brand_id,b.name AS brand_name
FROM public.places p
LEFT JOIN public.branches br ON br.place_id=p.id
LEFT JOIN public.brands b ON b.id=br.brand_id
WHERE br.id IS NOT NULL ORDER BY p.name,p.id;

-- Missing or contradictory legacy projection, missing endpoint or market.
SELECT p.id AS place_id,p.brand_id AS projected_brand_id,br.brand_id
FROM public.places p LEFT JOIN public.branches br ON br.place_id=p.id
WHERE p.brand_id IS DISTINCT FROM br.brand_id;

SELECT br.id,br.brand_id,br.place_id
FROM public.branches br
LEFT JOIN public.brands b ON b.id=br.brand_id
LEFT JOIN public.places p ON p.id=br.place_id
LEFT JOIN public.areas a ON a.id=p.area_id
LEFT JOIN public.governorates g ON g.id=a.governorate_id
LEFT JOIN public.brand_markets m ON m.brand_id=br.brand_id AND m.country_id=g.country_id
WHERE b.id IS NULL OR p.id IS NULL OR m.brand_id IS NULL;

-- Missing memberships against the explicitly reviewed location evidence.
SELECT s.brand_id,v.place_id
FROM public.brand_sources s
CROSS JOIN LATERAL jsonb_object_keys(coalesce(s.evidence->'locations','{}'::jsonb)) AS v(place_id)
LEFT JOIN public.branches br ON br.place_id::text=v.place_id AND br.brand_id=s.brand_id
WHERE s.provider='catalog_review' AND s.object_type='commercial_identity'
  AND s.verification_status='verified' AND br.id IS NULL;

-- Duplicate place assignments. Expect zero rows.
SELECT place_id,count(*) AS membership_count,array_agg(brand_id ORDER BY brand_id) AS brand_ids
FROM public.branches GROUP BY place_id HAVING count(*)>1;
COMMIT;
