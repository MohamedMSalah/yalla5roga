\set ON_ERROR_STOP on
SELECT current_database()='yalla_test_branches_restore'
   AND inet_server_addr()='127.0.0.1'::inet AS disposable \gset
\if :disposable
\else
 \quit 3
\endif

BEGIN;
DO $$
DECLARE
    destination uuid;
    canonical_brand uuid;
    membership uuid;
    watermark bigint;
BEGIN
    SELECT p.id,m.brand_id INTO STRICT destination,canonical_brand
    FROM public.discoverable_places p
    JOIN public.areas a ON a.id=p.area_id
    JOIN public.governorates g ON g.id=a.governorate_id
    JOIN public.brand_markets m ON m.country_id=g.country_id AND m.is_active
    LEFT JOIN public.branches br ON br.place_id=p.id
    WHERE br.id IS NULL
    ORDER BY p.id,m.brand_id LIMIT 1;

    -- A legacy importer should still produce exactly one authoritative link.
    UPDATE public.places SET brand_id=canonical_brand WHERE id=destination;
    SELECT id INTO STRICT membership FROM public.branches
    WHERE place_id=destination AND brand_id=canonical_brand;
    SELECT revision INTO STRICT watermark FROM public.catalog_state WHERE catalog_key='places';

    -- Replays keep the generated membership UUID and create no journal entry.
    PERFORM public.v2_set_place_branch(destination,canonical_brand);
    UPDATE public.places SET brand_id=canonical_brand WHERE id=destination AND brand_id IS DISTINCT FROM canonical_brand;
    IF NOT EXISTS (SELECT 1 FROM public.branches WHERE id=membership AND place_id=destination)
       OR EXISTS (SELECT FROM public.catalog_state WHERE catalog_key='places' AND revision<>watermark) THEN
        RAISE EXCEPTION 'Repeated branch operation changed the membership or revision';
    END IF;

    BEGIN
        INSERT INTO public.branches (place_id,brand_id) VALUES (destination,canonical_brand);
        RAISE EXCEPTION 'Duplicate branch insert succeeded';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO public.branches (place_id,brand_id) VALUES (gen_random_uuid(),canonical_brand);
        RAISE EXCEPTION 'Unknown place insert succeeded';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;

    BEGIN
        DELETE FROM public.brands WHERE id=canonical_brand;
        RAISE EXCEPTION 'Referenced brand deletion succeeded';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;

    -- Branch removal updates both legacy readers and the existing change feed.
    PERFORM public.v2_set_place_branch(destination,NULL);
    IF EXISTS (SELECT FROM public.branches WHERE place_id=destination)
       OR EXISTS (SELECT FROM public.places WHERE id=destination AND brand_id IS NOT NULL)
       OR NOT EXISTS (SELECT FROM public.discoverable_places WHERE id=destination)
       OR NOT EXISTS (
          SELECT FROM public.catalog_changes c JOIN public.catalog_state s USING (generation_id)
          WHERE s.catalog_key='places' AND c.revision>watermark AND c.entity_type='place'
            AND c.entity_id=destination::text AND c.operation='upsert'
       ) THEN
        RAISE EXCEPTION 'Detaching a branch did not preserve the place and publish its revision';
    END IF;
END;
$$;
ROLLBACK;
