-- Run on the dedicated V2 database only. Empty installations need no DROP.
-- ResetClone in accounts.ps1 owns the transaction, exclusive locks, account
-- comparisons and encrypted backup when the target is an actual legacy clone.
DO $reset$
DECLARE
  items text;
  obsolete_tables text[] := string_to_array(
    '_prisma_migrations account_deletion_media account_deletions chat_messages chat_reads countries default_starting_locations departure_reminder_preferences departure_reminders geographical_entities geographical_entity_aliases geographical_entity_sources group_invitations group_members groups media_assets meetup_calculations meetup_discovered_places meetup_discovery_batches meetup_discovery_places meetup_discovery_searches meetup_manual_participants meetup_preference_categories meetup_preference_search_regions meetup_preferences meetup_recommendations meetup_sessions notification_delivery_logs notification_events notifications outing_arrivals outing_attendance outing_drafts outing_guests outing_vote_options outing_votes outing_voting_round_options outing_voting_rounds outings password_recoveries password_recovery_limits place_brand_aliases place_brand_assets place_brand_category_defaults place_brand_identifiers place_brand_markets place_brands place_catalog_changes place_categories place_eligibility_audit place_eligibility_policies place_hours place_images place_prices place_rating_statistics place_review_blocks place_review_reports place_reviews place_source_records place_status_changes place_suppressions place_sync_lock place_sync_logs place_sync_runs place_vibes places saved_locations saved_outings saved_places search_regions starting_location_overrides user_fcm_tokens user_location_group_exclusions user_location_privacy users vibes',' ');
  obsolete_types text[] := string_to_array(
    'attendance_status brand_verification_status departure_reminder_status geography_classification_status group_role invitation_status location_visibility media_purpose media_status media_visibility meetup_budget_level meetup_calculation_status meetup_discovery_status meetup_optimization meetup_optimization_priority meetup_session_status meetup_session_type notification_channel notification_event_status notification_event_type notification_type outing_occasion outing_status outing_type outing_vibe place_brand_asset_kind place_eligibility_status place_review_report_reason place_review_report_status place_review_visibility price_level saved_location_type starting_location_override_source transportation_mode travel_fairness_mode vote_close_reason weekday',' ');
  obsolete_functions text[] := string_to_array(
    'advance_closed_meetup_version apply_place_review_statistics assign_place_search_region check_configured_geographical_roots classify_place_search_region clear_closed_starting_location_overrides clear_group_starting_location_overrides clear_guest_starting_location_overrides clear_stale_meetup_travel_estimates delete_account_location_requests enforce_configured_geographical_roots enforce_geographical_entity_parent enqueue_meetup_change initialize_outing_round_option initialize_outing_voting_round invalidate_departure_reminder_for_participant invalidate_departure_reminders_for_catalog_place invalidate_departure_reminders_for_group_member invalidate_departure_reminders_for_location invalidate_departure_reminders_for_outing invalidate_departure_reminders_for_user invalidate_meetup_calculations_for_place invalidate_meetup_calculations_for_session invalidate_meetup_candidate_category invalidate_meetup_candidate_fact invalidate_meetup_candidates invalidate_meetup_catalog_starting_points invalidate_meetup_default_inputs invalidate_meetup_exclusion_inputs invalidate_meetup_membership_inputs invalidate_meetup_outing_scope invalidate_meetup_personal_location_inputs invalidate_meetup_privacy_inputs invalidate_meetup_transport_inputs invalidate_meetup_user_inputs invalidate_starting_location_override mark_place_catalog_change meetup_inputs_already_dirty meetup_region_ring normalize_place_fields normalize_place_text record_eligibility_brand_catalog_change record_meetup_calculation_change record_meetup_session_change record_place_catalog_change record_place_rating_catalog_change reject_deleted_account',' ');
BEGIN
  IF current_database() <> 'yalla5roga_database_v2' OR current_schema() IS DISTINCT FROM 'public'
    OR current_user <> 'neondb_owner'
    OR current_setting('neon.project_id',true) IS DISTINCT FROM 'rough-mountain-69896781'
    OR current_setting('neon.branch_id',true) IS DISTINCT FROM 'br-fragrant-heart-avfm4h2t' THEN
    RAISE EXCEPTION 'Unexpected V2 destination';
  END IF;

  IF NOT EXISTS (SELECT FROM pg_class WHERE relnamespace='public'::regnamespace)
    AND NOT EXISTS (SELECT FROM pg_proc WHERE pronamespace='public'::regnamespace)
    AND NOT EXISTS (SELECT FROM pg_type WHERE typnamespace='public'::regnamespace) THEN
    RETURN;
  END IF;
  IF current_setting('yalla.v2_verified_clone_backup',true) IS DISTINCT FROM 'complete'
    OR to_regclass('public.geographical_entities') IS NULL OR to_regclass('public.place_source_records') IS NULL
    OR to_regclass('public.governorates') IS NOT NULL THEN
    RAISE EXCEPTION 'Nonempty target requires a verified legacy clone and matching account export';
  END IF;
  IF EXISTS(SELECT FROM pg_stat_activity WHERE datname=current_database() AND pid<>pg_backend_pid())
    OR EXISTS(SELECT FROM public.account_deletions WHERE completed_at IS NULL)
    OR EXISTS(SELECT FROM public.account_deletion_media) THEN
    RAISE EXCEPTION 'Other sessions or unfinished account deletion workflows exist';
  END IF;

  -- Do not cascade through unknown cross-schema objects, delete an extension,
  -- drop the schema, or replace its owner, grants and default privileges.
  IF EXISTS(SELECT FROM pg_extension WHERE extnamespace='public'::regnamespace)
    OR EXISTS(SELECT FROM pg_class WHERE relnamespace='public'::regnamespace AND
      (relkind NOT IN ('r','i','t') OR (relkind='r' AND relname <> ALL(obsolete_tables))))
    OR EXISTS(SELECT FROM pg_proc WHERE pronamespace='public'::regnamespace AND
      (prokind <> 'f' OR proname <> ALL(obsolete_functions)))
    OR EXISTS(SELECT FROM pg_type WHERE typnamespace='public'::regnamespace AND typtype='e' AND typname <> ALL(obsolete_types)) THEN
    RAISE EXCEPTION 'Review unexpected objects in the legacy catalog';
  END IF;

  SELECT string_agg(format('public.%I', relname), ', ' ORDER BY relname) INTO items FROM pg_class
    WHERE relnamespace='public'::regnamespace AND relkind='r' AND relname = ANY(obsolete_tables);
  EXECUTE 'DROP TABLE ' || items || ' RESTRICT';
  SELECT string_agg(format('public.%I(%s)',proname,pg_get_function_identity_arguments(oid)), ', ' ORDER BY oid)
    INTO items FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname = ANY(obsolete_functions);
  IF items IS NOT NULL THEN EXECUTE 'DROP FUNCTION ' || items || ' RESTRICT'; END IF;
  SELECT string_agg(format('public.%I',typname), ', ' ORDER BY typname) INTO items FROM pg_type
    WHERE typnamespace='public'::regnamespace AND typtype='e' AND typname = ANY(obsolete_types);
  IF items IS NOT NULL THEN EXECUTE 'DROP TYPE ' || items || ' RESTRICT'; END IF;
  IF EXISTS(SELECT FROM pg_class WHERE relnamespace='public'::regnamespace)
    OR EXISTS(SELECT FROM pg_proc WHERE pronamespace='public'::regnamespace)
    OR EXISTS(SELECT FROM pg_type WHERE typnamespace='public'::regnamespace) THEN
    RAISE EXCEPTION 'Unrecognized public objects remain; rolling back';
  END IF;
END
$reset$;
