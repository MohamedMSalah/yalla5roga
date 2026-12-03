-- Both the pre-reviewed target identity and the migration must match.
SELECT current_database()=:'expected_database' AND current_user=:'expected_role'
 AND COALESCE(current_setting('neon.project_id',true),'')=:'expected_project'
 AND COALESCE(current_setting('neon.branch_id',true),'')=:'expected_branch'
 AND current_schema()='public'
 AND EXISTS(SELECT FROM _prisma_migrations WHERE migration_name='20261202000000_database_v2_initial' AND finished_at IS NOT NULL AND rolled_back_at IS NULL)
 AS import_target_ok \gset
\if :import_target_ok
\else
  DO $$ BEGIN RAISE EXCEPTION 'Unexpected catalog target'; END $$;
\endif
SELECT pg_advisory_xact_lock(7802093784512);

