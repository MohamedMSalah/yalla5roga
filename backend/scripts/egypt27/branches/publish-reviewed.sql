-- Run inside the reviewed batch transaction after populating the temporary
-- reviewed_brands and reviewed_branches tables. See the catalogue runbook.
SELECT pg_advisory_xact_lock(hashtext('places-branch-create'));
LOCK TABLE public.brands IN SHARE ROW EXCLUSIVE MODE;
SELECT p.id FROM public.places p
JOIN reviewed_branches r ON r.place_id=p.id
ORDER BY p.id FOR NO KEY UPDATE OF p;

DO $$
BEGIN
    IF EXISTS (
        SELECT FROM reviewed_brands r
        LEFT JOIN public.brands b ON b.id=r.existing_brand_id
        WHERE r.identity_url !~ '^https://'
           OR (r.existing_brand_id IS NOT NULL AND (b.id IS NULL OR NOT b.is_active))
           OR (SELECT count(*) FROM reviewed_branches x WHERE x.identity_key=r.identity_key) < 2
    ) THEN
        RAISE EXCEPTION 'Brand review requires a verified identity and at least two distinct places';
    END IF;

    -- An exact label collision requests human review. It is never a match.
    IF EXISTS (
        SELECT FROM reviewed_brands r
        JOIN public.brands b ON b.normalized_name=r.normalized_name OR EXISTS (
            SELECT FROM public.brand_aliases a WHERE a.brand_id=b.id AND a.normalized_name=r.normalized_name
        )
        WHERE r.existing_brand_id IS NULL AND b.identity_key<>r.identity_key
    ) THEN
        RAISE EXCEPTION 'Possible existing brand. Resolve its canonical UUID before applying this batch';
    END IF;

    IF EXISTS (
        SELECT FROM reviewed_branches r
        JOIN reviewed_brands b USING (identity_key)
        LEFT JOIN public.places p ON p.id=r.place_id
        LEFT JOIN public.branches br ON br.place_id=p.id
        LEFT JOIN public.brands current_brand ON current_brand.id=br.brand_id
        WHERE p.id IS NULL OR p.name IS DISTINCT FROM r.expected_name
           OR p.address IS DISTINCT FROM r.expected_address
           OR p.area_id IS DISTINCT FROM r.expected_area_id
           OR r.location_url !~ '^https://' OR r.corroboration_url !~ '^https://'
           OR r.location_url=r.corroboration_url
           OR (current_brand.id IS NOT NULL AND current_brand.id IS DISTINCT FROM b.existing_brand_id
               AND (b.existing_brand_id IS NOT NULL OR current_brand.identity_key<>b.identity_key))
    ) THEN
        RAISE EXCEPTION 'Reviewed place changed or is already linked to another brand';
    END IF;

    -- A reused canonical database ID or the same exact point cannot establish
    -- distinct physical outlets. The reviewer must also check close venues.
    IF EXISTS (
        SELECT FROM reviewed_branches r JOIN public.places p ON p.id=r.place_id
        GROUP BY r.identity_key,p.latitude,p.longitude HAVING count(*)>1
    ) THEN
        RAISE EXCEPTION 'Reviewed batch contains co-located outlets for one brand';
    END IF;
END;
$$;

INSERT INTO public.brands (name, normalized_name, identity_key, verification_status)
SELECT r.name,r.normalized_name,r.identity_key,'verified'
FROM reviewed_brands r WHERE r.existing_brand_id IS NULL
ON CONFLICT (identity_key) DO NOTHING;

CREATE TEMP TABLE reviewed_targets ON COMMIT DROP AS
SELECT r.identity_key,r.identity_url,b.id AS brand_id
FROM reviewed_brands r JOIN public.brands b ON
    b.id=r.existing_brand_id OR (r.existing_brand_id IS NULL AND b.identity_key=r.identity_key);

DO $$
BEGIN
    IF EXISTS (
        SELECT FROM reviewed_targets r JOIN public.brands b ON b.id=r.brand_id WHERE NOT b.is_active
    ) OR EXISTS (
        SELECT FROM reviewed_targets r JOIN public.brand_sources s
          ON s.provider='catalog_review' AND s.object_type='commercial_identity' AND s.external_id=r.identity_key
        WHERE s.brand_id<>r.brand_id
    ) OR EXISTS (
        SELECT FROM reviewed_branches br JOIN reviewed_targets t USING (identity_key)
        JOIN public.places p ON p.id=br.place_id
        JOIN public.areas a ON a.id=p.area_id JOIN public.governorates g ON g.id=a.governorate_id
        JOIN public.brand_markets m ON m.brand_id=t.brand_id AND m.country_id=g.country_id
        WHERE NOT m.is_active
    ) THEN
        RAISE EXCEPTION 'Reviewed brand is inactive, has an inactive market or uses a conflicting evidence identity';
    END IF;
END;
$$;

UPDATE public.brands b SET verification_status='verified'
FROM reviewed_targets r WHERE b.id=r.brand_id AND b.verification_status<>'verified';

INSERT INTO public.brand_sources AS s (brand_id,provider,object_type,external_id,verification_status,evidence)
SELECT t.brand_id,'catalog_review','commercial_identity',t.identity_key,'verified',
       jsonb_build_object('identity_url',t.identity_url,'locations',jsonb_object_agg(r.place_id,
         jsonb_build_object('location_url',r.location_url,'corroboration_url',r.corroboration_url)))
FROM reviewed_targets t JOIN reviewed_branches r USING (identity_key)
GROUP BY t.brand_id,t.identity_key,t.identity_url
ON CONFLICT (provider,object_type,external_id) DO UPDATE
SET evidence = jsonb_build_object('identity_url',EXCLUDED.evidence->'identity_url',
    'locations',coalesce(s.evidence->'locations','{}'::jsonb) || (EXCLUDED.evidence->'locations')),
    verification_status='verified', updated_at=CURRENT_TIMESTAMP
WHERE s.verification_status<>'verified'
   OR s.evidence->'identity_url' IS DISTINCT FROM EXCLUDED.evidence->'identity_url'
   OR NOT (coalesce(s.evidence->'locations','{}'::jsonb) @> (EXCLUDED.evidence->'locations'));

INSERT INTO public.brand_markets (brand_id,country_id)
SELECT DISTINCT t.brand_id,g.country_id
FROM reviewed_branches r JOIN reviewed_targets t USING (identity_key)
JOIN public.places p ON p.id=r.place_id
JOIN public.areas a ON a.id=p.area_id JOIN public.governorates g ON g.id=a.governorate_id
ON CONFLICT (brand_id,country_id) DO NOTHING;

SELECT count(*) AS reviewed_memberships_processed FROM (
    SELECT public.v2_set_place_branch(r.place_id,t.brand_id)
    FROM reviewed_branches r JOIN reviewed_targets t USING (identity_key)
    ORDER BY r.place_id
) applied;

DO $$
BEGIN
    IF EXISTS (
        SELECT FROM reviewed_branches r JOIN reviewed_targets t USING (identity_key)
        LEFT JOIN public.branches br ON br.place_id=r.place_id AND br.brand_id=t.brand_id WHERE br.id IS NULL
    ) THEN
        RAISE EXCEPTION 'Reviewed brand assignment was not applied';
    END IF;
END;
$$;
