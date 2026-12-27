\set ON_ERROR_STOP on

-- Run as the isolated database owner with expected_database and runtime_role.
-- Configure the login and credentials independently from application releases.
SELECT current_database() = :'expected_database'
   AND current_user <> :'runtime_role'
   AND to_regclass('public.catalog_state') IS NOT NULL
   AND EXISTS (SELECT FROM pg_roles
     WHERE rolname = :'runtime_role' AND rolcanlogin AND NOT rolsuper AND NOT rolcreatedb
       AND NOT rolcreaterole AND NOT rolreplication AND NOT rolbypassrls) AS valid_target
\gset
\if :valid_target
\else
  -- Fail the calling deployment too. psql 18 ignores arguments to \quit.
  DO $$ BEGIN
    RAISE EXCEPTION 'Database V2 target or runtime role does not match.';
  END $$;
\endif

BEGIN;
GRANT USAGE ON SCHEMA public TO :"runtime_role";
GRANT SELECT (migration_name, finished_at, rolled_back_at)
 ON TABLE public._prisma_migrations TO :"runtime_role";

-- Reference geography and taxonomy are read-only for the application.
GRANT SELECT ON TABLE
 public.countries, public.governorates, public.areas, public.governorate_aliases,
 public.area_aliases, public.governorate_sources, public.area_sources, public.category_groups,
 public.place_categories, public.vibes, public.data_sources, public.place_eligibility_policies,
 public.place_external_ratings, public.discoverable_places, public.place_review_ranking,
 public.current_meetup_calculations, public.current_meetup_recommendations TO :"runtime_role";

-- PostgreSQL requires one UPDATE privilege for the reference row locks used
-- by publish, taxonomy, import and preference constraints.
GRANT UPDATE (updated_at) ON public.countries, public.governorates, public.areas,
 public.category_groups, public.place_categories TO :"runtime_role";
GRANT UPDATE (created_at) ON public.place_eligibility_policies TO :"runtime_role";

GRANT SELECT, INSERT, UPDATE ON public.users TO :"runtime_role";
REVOKE DELETE ON public.users FROM :"runtime_role";

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE
 public.user_notification_preferences, public.user_fcm_tokens,
 public.password_recoveries, public.password_recovery_limits,
 public.groups, public.group_members, public.group_invitations,
 public.outings, public.outing_participants, public.outing_attendance, public.outing_arrivals,
 public.outing_vote_options, public.outing_voting_rounds, public.outing_voting_round_options,
 public.outing_votes, public.outing_voting_views, public.outing_drafts, public.outing_draft_guests, public.outing_draft_places,
 public.saved_outings, public.saved_places, public.saved_locations, public.default_starting_locations,
 public.starting_location_overrides, public.user_location_privacy, public.group_location_privacy_overrides,
 public.meetup_sessions, public.meetup_participants, public.meetup_location_requests,
 public.meetup_preferences, public.meetup_preference_governorates, public.meetup_preference_categories,
 public.meetup_preference_budgets, public.meetup_calculations, public.meetup_calculation_participants,
 public.meetup_calculation_candidates, public.meetup_recommendations, public.meetup_travel_estimates,
 public.meetup_discovery_searches, public.meetup_discovery_batches, public.meetup_discovery_results,
 public.chat_messages, public.chat_reads, public.notifications, public.notification_events,
 public.notification_delivery_logs, public.departure_reminders, public.account_deletions, public.account_deletion_media,
 public.brands, public.brand_aliases, public.brand_sources, public.brand_markets, public.brand_category_defaults,
 public.places, public.branches, public.place_vibes, public.place_sources, public.place_import_candidates,
 public.place_sync_runs, public.place_sync_regions, public.place_sync_logs, public.place_sync_locks,
 public.place_status_history, public.place_suppressions, public.place_eligibility_history,
 public.media_assets, public.media_provenance, public.place_images, public.brand_assets,
 public.place_budgets, public.place_prices, public.place_opening_days, public.place_opening_intervals,
 public.place_opening_exceptions, public.place_exception_intervals,
 public.place_reviews, public.place_rating_statistics, public.place_review_reports, public.place_review_blocks,
 public.whatsapp_challenges, public.whatsapp_events, public.whatsapp_consent, public.whatsapp_dispatch TO :"runtime_role";

GRANT SELECT, UPDATE ON public.catalog_state TO :"runtime_role";
GRANT SELECT, INSERT ON public.catalog_changes TO :"runtime_role";
GRANT USAGE ON SEQUENCE public.catalog_changes_id_seq TO :"runtime_role";

-- The inbox trigger advances the account head and appends journal entries in
-- the notification transaction. Account erasure removes the entire private cursor.
GRANT SELECT, INSERT, DELETE ON public.notification_sync_heads, public.notification_sync_changes TO :"runtime_role";
GRANT UPDATE (cursor) ON public.notification_sync_heads TO :"runtime_role";

-- Includes functions invoked from V2 triggers under the application role.
-- Catalog generation reset remains an operator action.
GRANT EXECUTE ON FUNCTION
 public.v2_log_catalog(text,text,text), public.v2_rating_delta(uuid,smallint,boolean,integer),
 public.v2_invalidate_catalog_place(uuid), public.v2_stale_reminders(text,uuid),
 public.v2_close_voting(uuid), public.v2_resolve_tie(uuid,text,integer,timestamptz),
 public.v2_expire_private_inputs(), public.v2_restore_abandoned_leases(), public.v2_purge_invalid_fcm_tokens(),
 public.v2_chat_account_mention_pattern(text)
 TO :"runtime_role";
COMMIT;
