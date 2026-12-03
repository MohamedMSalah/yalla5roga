-- psql preflight for the one Prisma-managed creation path. Never execute the
-- baseline here: Prisma must execute and record it in the same deployment.
\set ON_ERROR_STOP on
SELECT current_database() = :'expected_database' AND current_user = :'expected_role'
 AND current_schema() = 'public'
 AND COALESCE(current_setting('neon.project_id', true),'') = :'expected_project'
 AND COALESCE(current_setting('neon.branch_id', true),'') = :'expected_branch'
 AND NOT EXISTS (SELECT FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
                  WHERE n.nspname='public' AND c.relkind IN ('r','p','v','m','S','f'))
 AND NOT EXISTS (SELECT FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE n.nspname='public')
 AND NOT EXISTS (SELECT FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public')
 AND EXISTS (SELECT FROM pg_available_extensions WHERE name='postgis') AS target_ready \gset
\if :target_ready
  \echo 'Verified empty target. Apply only backend/prisma/migrations with prisma migrate deploy.'
\else
  DO $$ BEGIN RAISE EXCEPTION 'Unexpected target, existing application objects, or missing PostGIS'; END $$;
\endif
