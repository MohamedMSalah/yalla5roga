BEGIN;

SET LOCAL lock_timeout = '5s';
LOCK TABLE public.places IN SHARE ROW EXCLUSIVE MODE;

CREATE TABLE IF NOT EXISTS public.branches (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    brand_id uuid NOT NULL,
    place_id uuid NOT NULL,
    created_at timestamptz(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamptz(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT branches_pkey PRIMARY KEY (id),
    CONSTRAINT branches_place_id_key UNIQUE (place_id),
    CONSTRAINT branches_brand_id_fkey FOREIGN KEY (brand_id)
        REFERENCES public.brands(id) ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT branches_place_id_fkey FOREIGN KEY (place_id)
        REFERENCES public.places(id) ON DELETE CASCADE ON UPDATE NO ACTION
);

CREATE INDEX IF NOT EXISTS branches_brand_id_idx ON public.branches(brand_id);

INSERT INTO public.branches (brand_id, place_id)
SELECT brand_id, id
FROM public.places
WHERE brand_id IS NOT NULL
ON CONFLICT (place_id) DO NOTHING;

DO $$
BEGIN
    IF EXISTS (
        SELECT FROM public.places p
        LEFT JOIN public.branches br ON br.place_id = p.id
        WHERE p.brand_id IS DISTINCT FROM br.brand_id
    ) THEN
        RAISE EXCEPTION 'Catalogue branch backfill differs from existing place assignments';
    END IF;
END;
$$;

COMMENT ON TABLE public.branches IS 'Authoritative relationship between a commercial brand and a canonical physical place.';
COMMENT ON COLUMN public.places.brand_id IS 'Compatibility projection of branches.brand_id. Legacy writes are translated into branch mutations.';
COMMENT ON COLUMN public.branches.place_id IS 'Canonical physical destination used by clients and application records.';

-- Application and import writers lock the place before modifying its branch.
CREATE OR REPLACE FUNCTION public.v2_set_place_branch(p_place_id uuid, p_brand_id uuid)
RETURNS void LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    PERFORM FROM public.places WHERE id = p_place_id FOR NO KEY UPDATE;
    IF NOT FOUND THEN
        RAISE foreign_key_violation USING MESSAGE = 'Branch place does not exist';
    END IF;

    IF p_brand_id IS NULL THEN
        DELETE FROM public.branches WHERE place_id = p_place_id;
    ELSE
        INSERT INTO public.branches AS br (place_id, brand_id)
        VALUES (p_place_id, p_brand_id)
        ON CONFLICT (place_id) DO UPDATE SET brand_id = EXCLUDED.brand_id
        WHERE br.brand_id IS DISTINCT FROM EXCLUDED.brand_id;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.v2_project_branch_to_place()
RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    destination uuid;
    projected_brand uuid;
BEGIN
    IF TG_OP = 'DELETE' THEN
        destination := OLD.place_id;
    ELSE
        destination := NEW.place_id;
        projected_brand := NEW.brand_id;
    END IF;

    -- Reuse the existing geography/market checks and place change journal.
    UPDATE public.places SET brand_id = projected_brand
    WHERE id = destination AND brand_id IS DISTINCT FROM projected_brand;
    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.v2_check_branch_update()
RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.place_id IS DISTINCT FROM OLD.place_id THEN
        RAISE check_violation USING MESSAGE = 'Branch id and place_id are immutable';
    END IF;
    NEW.updated_at := CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;

-- Accept legacy writes as commands. Stop when a branch write has already
-- applied the same value, so the round trip never writes a second copy.
CREATE OR REPLACE FUNCTION public.v2_accept_legacy_place_brand()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    current_brand uuid;
BEGIN
    SELECT brand_id INTO current_brand FROM public.branches WHERE place_id = NEW.id;
    IF NEW.brand_id IS DISTINCT FROM current_brand THEN
        PERFORM public.v2_set_place_branch(NEW.id, NEW.brand_id);
    END IF;
    RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.v2_accept_legacy_place_brand() FROM PUBLIC;

CREATE OR REPLACE TRIGGER branches_project_place
    AFTER INSERT OR DELETE OR UPDATE OF brand_id ON public.branches
    FOR EACH ROW EXECUTE FUNCTION public.v2_project_branch_to_place();

CREATE OR REPLACE TRIGGER branches_check_update
    BEFORE UPDATE ON public.branches
    FOR EACH ROW EXECUTE FUNCTION public.v2_check_branch_update();

CREATE OR REPLACE TRIGGER place_branch_legacy_insert
    AFTER INSERT ON public.places
    FOR EACH ROW WHEN (NEW.brand_id IS NOT NULL)
    EXECUTE FUNCTION public.v2_accept_legacy_place_brand();

CREATE OR REPLACE TRIGGER place_branch_legacy_update
    AFTER UPDATE OF brand_id ON public.places
    FOR EACH ROW WHEN (OLD.brand_id IS DISTINCT FROM NEW.brand_id)
    EXECUTE FUNCTION public.v2_accept_legacy_place_brand();

-- Carry over explicitly granted place privileges for the existing runtime.
-- Owners and membership through an explicitly granted role work as before.
DO $$
DECLARE
    grant_entry record;
BEGIN
    FOR grant_entry IN
        SELECT r.rolname, acl.privilege_type
        FROM pg_class c
        CROSS JOIN LATERAL aclexplode(c.relacl) acl
        JOIN pg_roles r ON r.oid = acl.grantee
        WHERE c.oid = 'public.places'::regclass AND acl.grantee <> c.relowner
          AND acl.privilege_type IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE')
    LOOP
        EXECUTE format('GRANT %s ON public.branches TO %I', grant_entry.privilege_type, grant_entry.rolname);
    END LOOP;
END;
$$;

COMMIT;
