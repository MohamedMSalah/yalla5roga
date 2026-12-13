-- Isolated rehearsal only. Never included in prisma migrate deploy.
-- Run in a fresh disposable database as its schema administrator.
BEGIN;
DO $guard$
BEGIN
  IF current_database() !~ '^yalla_test[a-z0-9_]*$' THEN
    RAISE EXCEPTION 'Expected disposable yalla_test database';
  END IF;
END
$guard$;

CREATE ROLE yalla_runtime NOLOGIN NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOINHERIT;
CREATE ROLE yalla_routing NOLOGIN NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOINHERIT;
CREATE ROLE yalla_metrics NOLOGIN NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOINHERIT;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO yalla_runtime, yalla_routing, yalla_metrics;

-- No broad service grants. A purpose-specific service policy is required before
-- allowing cross-user reads. No implicit privileges for monitoring or backups.
DO $policies$
DECLARE
  t text;
  predicate text;
  actor constant text := 'NULLIF(current_setting(''app.user_id'', true), '''')';
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'saved_locations','saved_location_group_permissions','default_starting_locations',
    'starting_location_overrides','user_location_privacy','group_location_privacy_overrides',
    'user_notification_preferences','saved_outings','saved_places','outing_drafts',
    'outing_draft_guests','outing_draft_places','notifications','notification_sync_heads',
    'notification_sync_changes','media_assets','outing_participants','chat_messages',
    'meetup_participants','meetup_sessions','meetup_location_requests','meetup_travel_estimates'
  ] LOOP
    predicate := CASE
      WHEN t IN ('outing_draft_guests','outing_draft_places') THEN
        'EXISTS (SELECT 1 FROM public.outing_drafts d WHERE d.id = ' || quote_ident(t) || '.draft_id AND d.user_id = ' || actor || ')'
      WHEN t = 'media_assets' THEN 'owner_user_id = ' || actor
      WHEN t = 'chat_messages' THEN
        'deleted_at IS NULL AND EXISTS (SELECT 1 FROM public.outing_participants p WHERE p.outing_id = chat_messages.outing_id AND p.status = ''accepted'' AND p.user_id = ' || actor || ')'
      WHEN t = 'meetup_sessions' THEN
        'EXISTS (SELECT 1 FROM public.meetup_participants p WHERE p.meetup_session_id = meetup_sessions.id AND p.participation_status = ''accepted'' AND p.user_id = ' || actor || ')'
      WHEN t IN ('meetup_location_requests','meetup_travel_estimates') THEN
        'EXISTS (SELECT 1 FROM public.meetup_participants p WHERE p.id = ' || quote_ident(t) || '.participant_id AND p.participation_status = ''accepted'' AND p.user_id = ' || actor || ')'
      ELSE 'user_id = ' || actor
    END;
    EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC', t);
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY', t);
    EXECUTE format('GRANT SELECT ON public.%I TO yalla_runtime', t);
    EXECUTE format('CREATE POLICY actor_read ON public.%I FOR SELECT TO yalla_runtime USING (%s)', t, predicate);
    IF t IN ('notifications','notification_sync_heads','notification_sync_changes',
        'media_assets','outing_participants','chat_messages','meetup_participants','meetup_sessions',
        'meetup_location_requests','meetup_travel_estimates') THEN CONTINUE; END IF;
    EXECUTE format('GRANT INSERT, UPDATE, DELETE ON public.%I TO yalla_runtime', t);
    EXECUTE format('CREATE POLICY actor_create ON public.%I FOR INSERT TO yalla_runtime WITH CHECK (%s)', t, predicate);
    EXECUTE format('CREATE POLICY actor_change ON public.%I FOR UPDATE TO yalla_runtime USING (%s) WITH CHECK (%s)', t, predicate, predicate);
    EXECUTE format('CREATE POLICY actor_remove ON public.%I FOR DELETE TO yalla_runtime USING (%s)', t, predicate);
  END LOOP;
END
$policies$;
COMMIT;
