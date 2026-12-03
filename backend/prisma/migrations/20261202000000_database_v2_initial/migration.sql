BEGIN;
SET LOCAL TIME ZONE 'UTC';
-- V2 initial database schema generated with Prisma 6.19.1.
CREATE EXTENSION IF NOT EXISTS postgis;

-- CreateSchema
CREATE SCHEMA IF NOT EXISTS "public";

-- CreateEnum
CREATE TYPE "transportation_mode" AS ENUM ('CAR', 'MOTORCYCLE', 'METRO', 'WALKING', 'BICYCLE', 'MOTOR_SCOOTER', 'TAXI');

-- CreateEnum
CREATE TYPE "users_status" AS ENUM ('active', 'disabled', 'deletion_pending');

-- CreateEnum
CREATE TYPE "user_fcm_tokens_platform" AS ENUM ('android', 'ios', 'web');

-- CreateEnum
CREATE TYPE "geography_status" AS ENUM ('pending', 'verified', 'inactive');

-- CreateEnum
CREATE TYPE "areas_area_type" AS ENUM ('district', 'neighborhood', 'locality', 'settlement', 'other');

-- CreateEnum
CREATE TYPE "brand_verification_status" AS ENUM ('unverified', 'verified', 'review');

-- CreateEnum
CREATE TYPE "operational_status" AS ENUM ('unknown', 'open', 'temporarily_closed', 'permanently_closed');

-- CreateEnum
CREATE TYPE "places_publication_status" AS ENUM ('draft', 'review', 'published', 'archived');

-- CreateEnum
CREATE TYPE "eligibility_status" AS ENUM ('unknown', 'eligible', 'excluded', 'review_pending');

-- CreateEnum
CREATE TYPE "place_sources_source_status" AS ENUM ('active', 'missing', 'retired');

-- CreateEnum
CREATE TYPE "place_import_candidates_status" AS ENUM ('pending', 'matched', 'imported', 'rejected', 'review', 'failed');

-- CreateEnum
CREATE TYPE "place_sync_runs_status" AS ENUM ('queued', 'running', 'completed', 'partial', 'failed', 'cancelled');

-- CreateEnum
CREATE TYPE "place_sync_regions_status" AS ENUM ('pending', 'running', 'completed', 'partial', 'failed');

-- CreateEnum
CREATE TYPE "place_sync_logs_level" AS ENUM ('info', 'warning', 'error');

-- CreateEnum
CREATE TYPE "media_assets_storage_type" AS ENUM ('r2', 'external');

-- CreateEnum
CREATE TYPE "media_assets_purpose" AS ENUM ('profile', 'group', 'outing', 'place_image', 'brand_logo', 'brand_cover', 'chat');

-- CreateEnum
CREATE TYPE "media_assets_visibility" AS ENUM ('public', 'private');

-- CreateEnum
CREATE TYPE "media_assets_status" AS ENUM ('pending', 'ready', 'failed', 'archived');

-- CreateEnum
CREATE TYPE "media_provenance_rights_status" AS ENUM ('pending', 'approved', 'rejected');

-- CreateEnum
CREATE TYPE "media_provenance_availability_status" AS ENUM ('unchecked', 'available', 'unavailable');

-- CreateEnum
CREATE TYPE "place_images_image_role" AS ENUM ('cover', 'gallery');

-- CreateEnum
CREATE TYPE "place_images_identity_status" AS ENUM ('pending', 'verified', 'rejected');

-- CreateEnum
CREATE TYPE "place_images_publication_status" AS ENUM ('draft', 'published', 'archived');

-- CreateEnum
CREATE TYPE "brand_assets_asset_type" AS ENUM ('logo', 'cover');

-- CreateEnum
CREATE TYPE "brand_assets_identity_status" AS ENUM ('pending', 'verified', 'rejected');

-- CreateEnum
CREATE TYPE "place_budgets_budget_level" AS ENUM ('free', 'budget', 'moderate', 'expensive', 'luxury');

-- CreateEnum
CREATE TYPE "place_prices_pricing_unit" AS ENUM ('per_person', 'per_item', 'per_group', 'admission', 'other');

-- CreateEnum
CREATE TYPE "weekday" AS ENUM ('monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday');

-- CreateEnum
CREATE TYPE "opening_day_status" AS ENUM ('open', 'closed', 'unknown');

-- CreateEnum
CREATE TYPE "place_reviews_moderation_status" AS ENUM ('visible', 'hidden');

-- CreateEnum
CREATE TYPE "place_review_reports_reason" AS ENUM ('spam', 'harassment', 'inappropriate', 'off_topic', 'other');

-- CreateEnum
CREATE TYPE "place_review_reports_status" AS ENUM ('open', 'dismissed', 'actioned');

-- CreateEnum
CREATE TYPE "group_invitations_status" AS ENUM ('pending', 'accepted', 'declined', 'expired', 'revoked');

-- CreateEnum
CREATE TYPE "outing_type" AS ENUM ('group', 'special_event');

-- CreateEnum
CREATE TYPE "outing_occasion" AS ENUM ('none', 'birthday', 'wedding', 'celebration', 'other');

-- CreateEnum
CREATE TYPE "outings_status" AS ENUM ('draft', 'voting', 'confirmed', 'cancelled', 'past');

-- CreateEnum
CREATE TYPE "outings_resolution_method" AS ENUM ('direct', 'highest_votes', 'revote', 'random_tie_break', 'owner_decision');

-- CreateEnum
CREATE TYPE "outing_participants_participation_source" AS ENUM ('creator', 'group_membership', 'explicit_invitation');

-- CreateEnum
CREATE TYPE "outing_participants_status" AS ENUM ('pending', 'accepted', 'declined', 'expired', 'revoked');

-- CreateEnum
CREATE TYPE "outing_attendance_status" AS ENUM ('going', 'maybe', 'not_going');

-- CreateEnum
CREATE TYPE "outing_arrivals_verification_method" AS ENUM ('gps', 'approved_manual', 'legacy');

-- CreateEnum
CREATE TYPE "outing_voting_rounds_status" AS ENUM ('active', 'closed', 'cancelled');

-- CreateEnum
CREATE TYPE "outing_voting_rounds_close_reason" AS ENUM ('all_voted', 'deadline', 'unique_winner', 'tie', 'owner_confirmed', 'zero_votes', 'cancelled');

-- CreateEnum
CREATE TYPE "saved_locations_location_type" AS ENUM ('home', 'work', 'university', 'gym', 'custom');

-- CreateEnum
CREATE TYPE "starting_location_overrides_source_type" AS ENUM ('default_location', 'personal_location', 'saved_place', 'manual_point');

-- CreateEnum
CREATE TYPE "location_visibility" AS ENUM ('approximate', 'hidden');

-- CreateEnum
CREATE TYPE "meetup_sessions_session_type" AS ENUM ('group', 'standalone');

-- CreateEnum
CREATE TYPE "meetup_sessions_status" AS ENUM ('active', 'completed', 'cancelled', 'expired');

-- CreateEnum
CREATE TYPE "meetup_participants_participant_type" AS ENUM ('registered_user', 'manual');

-- CreateEnum
CREATE TYPE "meetup_participants_participation_status" AS ENUM ('pending', 'accepted', 'declined', 'removed');

-- CreateEnum
CREATE TYPE "meetup_participants_location_status" AS ENUM ('available', 'unavailable', 'consent_required', 'expired');

-- CreateEnum
CREATE TYPE "meetup_location_requests_status" AS ENUM ('pending', 'accepted', 'declined', 'expired', 'cancelled');

-- CreateEnum
CREATE TYPE "meetup_preferences_optimization_mode" AS ENUM ('balanced', 'equal_travel', 'fastest_overall', 'shortest_distance');

-- CreateEnum
CREATE TYPE "meetup_preference_budgets_budget_level" AS ENUM ('affordable', 'moderate', 'expensive');

-- CreateEnum
CREATE TYPE "meetup_calculations_status" AS ENUM ('queued', 'calculating', 'ready', 'partial', 'stale', 'failed', 'no_matching_venues', 'routing_unavailable', 'insufficient_data');

-- CreateEnum
CREATE TYPE "meetup_calculation_participants_routing_status" AS ENUM ('included', 'unavailable', 'unsupported_mode', 'no_route', 'consent_missing');

-- CreateEnum
CREATE TYPE "meetup_calculation_candidates_routing_status" AS ENUM ('pending', 'routed', 'partial', 'unreachable', 'excluded');

-- CreateEnum
CREATE TYPE "meetup_travel_estimates_route_status" AS ENUM ('available', 'unavailable', 'unsupported_mode');

-- CreateEnum
CREATE TYPE "meetup_discovery_searches_status" AS ENUM ('running', 'completed', 'partial', 'exhausted', 'failed', 'cancelled', 'superseded', 'expired', 'limit_reached');

-- CreateEnum
CREATE TYPE "meetup_discovery_batches_status" AS ENUM ('queued', 'running', 'completed', 'partial', 'failed', 'cancelled');

-- CreateEnum
CREATE TYPE "notification_events_channel" AS ENUM ('push', 'whatsapp', 'realtime');

-- CreateEnum
CREATE TYPE "notification_events_status" AS ENUM ('pending', 'processing', 'sent', 'failed', 'dead', 'cancelled');

-- CreateEnum
CREATE TYPE "notification_delivery_logs_status" AS ENUM ('sent', 'delivered', 'failed', 'rejected');

-- CreateEnum
CREATE TYPE "departure_reminders_status" AS ENUM ('pending', 'processing', 'sent', 'cancelled', 'stale', 'failed', 'skipped');

-- CreateEnum
CREATE TYPE "account_deletions_status" AS ENUM ('requested', 'processing', 'partial', 'completed', 'failed');

-- CreateEnum
CREATE TYPE "account_deletion_media_status" AS ENUM ('pending', 'deleted', 'failed', 'retained_shared');

-- CreateEnum
CREATE TYPE "catalog_changes_entity_type" AS ENUM ('country', 'governorate', 'area', 'category_group', 'category', 'vibe', 'brand', 'place', 'image', 'rating', 'budget', 'opening_hours');

-- CreateEnum
CREATE TYPE "catalog_changes_operation" AS ENUM ('upsert', 'delete');

-- CreateTable
CREATE TABLE "users" (
    "id" VARCHAR(128) NOT NULL,
    "name" VARCHAR(100) NOT NULL,
    "phone" VARCHAR(16) NOT NULL,
    "password_hash" VARCHAR(255),
    "profile_media_id" UUID,
    "default_country_id" UUID,
    "preferred_language" VARCHAR(35) NOT NULL DEFAULT 'en',
    "default_transport_mode" "transportation_mode",
    "status" "users_status" NOT NULL DEFAULT 'active',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "users_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "user_notification_preferences" (
    "user_id" VARCHAR(128) NOT NULL,
    "push_enabled" BOOLEAN NOT NULL DEFAULT true,
    "group_notifications" BOOLEAN NOT NULL DEFAULT true,
    "outing_notifications" BOOLEAN NOT NULL DEFAULT true,
    "voting_notifications" BOOLEAN NOT NULL DEFAULT true,
    "chat_notifications" BOOLEAN NOT NULL DEFAULT true,
    "meetup_notifications" BOOLEAN NOT NULL DEFAULT true,
    "departure_reminders" BOOLEAN NOT NULL DEFAULT false,
    "preparation_minutes" SMALLINT NOT NULL DEFAULT 10,
    "whatsapp_enabled" BOOLEAN NOT NULL DEFAULT false,
    "whatsapp_consent_at" TIMESTAMPTZ(6),
    "whatsapp_policy_version" VARCHAR(64),
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "user_notification_preferences_pkey" PRIMARY KEY ("user_id")
);

-- CreateTable
CREATE TABLE "user_fcm_tokens" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "user_id" VARCHAR(128) NOT NULL,
    "token" VARCHAR(512) NOT NULL,
    "platform" "user_fcm_tokens_platform" NOT NULL,
    "last_seen_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "invalidated_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "user_fcm_tokens_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "password_recoveries" (
    "request_hash" CHAR(64) NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,
    "password_version" CHAR(64) NOT NULL,
    "proof_hash" CHAR(64),
    "reset_hash" CHAR(64),
    "expires_at" TIMESTAMPTZ(6) NOT NULL,
    "consumed_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "password_recoveries_pkey" PRIMARY KEY ("request_hash")
);

-- CreateTable
CREATE TABLE "password_recovery_limits" (
    "key" CHAR(64) NOT NULL,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "expires_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "password_recovery_limits_pkey" PRIMARY KEY ("key")
);

-- CreateTable
CREATE TABLE "countries" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "iso2" CHAR(2) NOT NULL,
    "iso3" CHAR(3) NOT NULL,
    "name_en" VARCHAR(100) NOT NULL,
    "name_ar" VARCHAR(100) NOT NULL,
    "calling_code" VARCHAR(8) NOT NULL,
    "default_currency" CHAR(3) NOT NULL,
    "default_language" VARCHAR(35) NOT NULL,
    "supported_languages" VARCHAR(35)[] NOT NULL,
    "default_timezone" VARCHAR(100) NOT NULL,
    "supported_timezones" VARCHAR(100)[] NOT NULL,
    "flag_key" VARCHAR(100),
    "center_latitude" DOUBLE PRECISION NOT NULL,
    "center_longitude" DOUBLE PRECISION NOT NULL,
    "default_zoom" DOUBLE PRECISION NOT NULL,
    "boundary" geometry(MultiPolygon,4326),
    "is_active" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "countries_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "governorates" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "country_id" UUID NOT NULL,
    "name_en" VARCHAR(150) NOT NULL,
    "name_ar" VARCHAR(150) NOT NULL,
    "normalized_name" VARCHAR(200) NOT NULL,
    "administrative_code" VARCHAR(64),
    "timezone" VARCHAR(100),
    "center_latitude" DOUBLE PRECISION,
    "center_longitude" DOUBLE PRECISION,
    "boundary" geometry(MultiPolygon,4326),
    "status" "geography_status" NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "governorates_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "areas" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "governorate_id" UUID NOT NULL,
    "name_en" VARCHAR(150) NOT NULL,
    "name_ar" VARCHAR(150) NOT NULL,
    "normalized_name" VARCHAR(200) NOT NULL,
    "area_type" "areas_area_type" NOT NULL,
    "center_latitude" DOUBLE PRECISION,
    "center_longitude" DOUBLE PRECISION,
    "boundary" geometry(MultiPolygon,4326),
    "confidence" DOUBLE PRECISION,
    "status" "geography_status" NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "areas_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "governorate_aliases" (
    "governorate_id" UUID NOT NULL,
    "locale" VARCHAR(35) NOT NULL,
    "name" VARCHAR(200) NOT NULL,
    "normalized_name" VARCHAR(200) NOT NULL,

    CONSTRAINT "governorate_aliases_pkey" PRIMARY KEY ("governorate_id","locale","normalized_name")
);

-- CreateTable
CREATE TABLE "area_aliases" (
    "area_id" UUID NOT NULL,
    "locale" VARCHAR(35) NOT NULL,
    "name" VARCHAR(200) NOT NULL,
    "normalized_name" VARCHAR(200) NOT NULL,

    CONSTRAINT "area_aliases_pkey" PRIMARY KEY ("area_id","locale","normalized_name")
);

-- CreateTable
CREATE TABLE "governorate_sources" (
    "governorate_id" UUID NOT NULL,
    "provider" VARCHAR(64) NOT NULL,
    "object_type" VARCHAR(64) NOT NULL,
    "external_id" VARCHAR(160) NOT NULL,
    "source_version" VARCHAR(160),
    "license" VARCHAR(128) NOT NULL,
    "attribution" VARCHAR(1000) NOT NULL,
    "evidence" JSONB NOT NULL DEFAULT '{}',
    "last_synced_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "governorate_sources_pkey" PRIMARY KEY ("provider","object_type","external_id")
);

-- CreateTable
CREATE TABLE "area_sources" (
    "area_id" UUID NOT NULL,
    "provider" VARCHAR(64) NOT NULL,
    "object_type" VARCHAR(64) NOT NULL,
    "external_id" VARCHAR(160) NOT NULL,
    "source_version" VARCHAR(160),
    "license" VARCHAR(128) NOT NULL,
    "attribution" VARCHAR(1000) NOT NULL,
    "evidence" JSONB NOT NULL DEFAULT '{}',
    "last_synced_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "area_sources_pkey" PRIMARY KEY ("provider","object_type","external_id")
);

-- CreateTable
CREATE TABLE "category_groups" (
    "id" VARCHAR(64) NOT NULL,
    "name_en" VARCHAR(100) NOT NULL,
    "name_ar" VARCHAR(100) NOT NULL,
    "icon_key" VARCHAR(100),
    "sort_order" INTEGER NOT NULL DEFAULT 0,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "category_groups_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_categories" (
    "id" VARCHAR(64) NOT NULL,
    "category_group_id" VARCHAR(64) NOT NULL,
    "name_en" VARCHAR(100) NOT NULL,
    "name_ar" VARCHAR(100) NOT NULL,
    "icon_key" VARCHAR(100) NOT NULL,
    "map_pin_asset_key" VARCHAR(150) NOT NULL,
    "sort_order" INTEGER NOT NULL DEFAULT 0,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_categories_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "vibes" (
    "id" VARCHAR(64) NOT NULL,
    "name_en" VARCHAR(100) NOT NULL,
    "name_ar" VARCHAR(100) NOT NULL,
    "icon_key" VARCHAR(100),
    "sort_order" INTEGER NOT NULL DEFAULT 0,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "vibes_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_vibes" (
    "place_id" UUID NOT NULL,
    "vibe_id" VARCHAR(64) NOT NULL,
    "source" VARCHAR(64) NOT NULL,
    "confidence" DOUBLE PRECISION,
    "evidence" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_vibes_pkey" PRIMARY KEY ("place_id","vibe_id")
);

-- CreateTable
CREATE TABLE "brands" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "name" VARCHAR(150) NOT NULL,
    "name_en" VARCHAR(150),
    "name_ar" VARCHAR(150),
    "normalized_name" VARCHAR(200) NOT NULL,
    "identity_key" VARCHAR(200) NOT NULL,
    "description" TEXT,
    "website" VARCHAR(2048),
    "verification_status" "brand_verification_status" NOT NULL,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "brands_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "brand_aliases" (
    "brand_id" UUID NOT NULL,
    "locale" VARCHAR(35) NOT NULL,
    "name" VARCHAR(150) NOT NULL,
    "normalized_name" VARCHAR(200) NOT NULL,

    CONSTRAINT "brand_aliases_pkey" PRIMARY KEY ("brand_id","locale","normalized_name")
);

-- CreateTable
CREATE TABLE "brand_sources" (
    "brand_id" UUID NOT NULL,
    "provider" VARCHAR(64) NOT NULL,
    "object_type" VARCHAR(64) NOT NULL,
    "external_id" VARCHAR(160) NOT NULL,
    "verification_status" "brand_verification_status" NOT NULL,
    "evidence" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "brand_sources_pkey" PRIMARY KEY ("provider","object_type","external_id")
);

-- CreateTable
CREATE TABLE "brand_markets" (
    "brand_id" UUID NOT NULL,
    "country_id" UUID NOT NULL,
    "name_en" VARCHAR(150),
    "name_ar" VARCHAR(150),
    "website" VARCHAR(2048),
    "description" TEXT,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "brand_markets_pkey" PRIMARY KEY ("brand_id","country_id")
);

-- CreateTable
CREATE TABLE "brand_category_defaults" (
    "brand_id" UUID NOT NULL,
    "category_id" VARCHAR(64) NOT NULL,
    "sort_order" INTEGER NOT NULL DEFAULT 0,

    CONSTRAINT "brand_category_defaults_pkey" PRIMARY KEY ("brand_id","category_id")
);

-- CreateTable
CREATE TABLE "places" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "area_id" UUID NOT NULL,
    "brand_id" UUID,
    "category_id" VARCHAR(64) NOT NULL,
    "name" VARCHAR(200) NOT NULL,
    "name_en" VARCHAR(200),
    "name_ar" VARCHAR(200),
    "normalized_name" VARCHAR(250) NOT NULL,
    "branch_name" VARCHAR(150),
    "description" TEXT,
    "address" VARCHAR(1000),
    "normalized_address" VARCHAR(1000),
    "latitude" DOUBLE PRECISION NOT NULL,
    "longitude" DOUBLE PRECISION NOT NULL,
    "location" geometry(Point,4326) GENERATED ALWAYS AS (ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)) STORED NOT NULL,
    "phone" VARCHAR(100),
    "website" VARCHAR(2048),
    "timezone" VARCHAR(100),
    "operational_status" "operational_status" NOT NULL,
    "publication_status" "places_publication_status" NOT NULL,
    "eligibility_status" "eligibility_status" NOT NULL,
    "eligibility_policy_version" INTEGER,
    "geography_confidence" DOUBLE PRECISION,
    "geography_verified_at" TIMESTAMPTZ(6),
    "last_verified_at" TIMESTAMPTZ(6),
    "featured" BOOLEAN NOT NULL DEFAULT false,
    "manually_managed" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "places_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "data_sources" (
    "id" VARCHAR(64) NOT NULL,
    "name" VARCHAR(150) NOT NULL,
    "website" VARCHAR(2048),
    "default_license" VARCHAR(128),
    "attribution" VARCHAR(1000),
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "configuration" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "data_sources_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_sources" (
    "source_id" VARCHAR(64) NOT NULL,
    "object_type" VARCHAR(64) NOT NULL,
    "external_id" VARCHAR(160) NOT NULL,
    "place_id" UUID NOT NULL,
    "source_release" VARCHAR(160),
    "source_url" VARCHAR(2048),
    "license" VARCHAR(128) NOT NULL,
    "attribution" VARCHAR(1000) NOT NULL,
    "source_payload" JSONB NOT NULL,
    "match_confidence" DOUBLE PRECISION,
    "first_seen_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "last_seen_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "missing_count" INTEGER NOT NULL DEFAULT 0,
    "last_absence_release" VARCHAR(160),
    "source_status" "place_sources_source_status" NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_sources_pkey" PRIMARY KEY ("source_id","object_type","external_id")
);

-- CreateTable
CREATE TABLE "place_import_candidates" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "run_id" UUID NOT NULL,
    "source_id" VARCHAR(64) NOT NULL,
    "object_type" VARCHAR(64) NOT NULL,
    "external_id" VARCHAR(160) NOT NULL,
    "raw_payload" JSONB NOT NULL,
    "matched_place_id" UUID,
    "matched_area_id" UUID,
    "match_confidence" DOUBLE PRECISION,
    "status" "place_import_candidates_status" NOT NULL,
    "reason" VARCHAR(500),
    "expires_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_import_candidates_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_sync_runs" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "source_id" VARCHAR(64) NOT NULL,
    "country_id" UUID NOT NULL,
    "source_release" VARCHAR(160),
    "status" "place_sync_runs_status" NOT NULL,
    "started_at" TIMESTAMPTZ(6),
    "completed_at" TIMESTAMPTZ(6),
    "dry_run" BOOLEAN NOT NULL DEFAULT false,
    "coverage_complete" BOOLEAN NOT NULL DEFAULT false,
    "processed_count" INTEGER NOT NULL DEFAULT 0,
    "imported_count" INTEGER NOT NULL DEFAULT 0,
    "updated_count" INTEGER NOT NULL DEFAULT 0,
    "skipped_count" INTEGER NOT NULL DEFAULT 0,
    "closed_count" INTEGER NOT NULL DEFAULT 0,
    "failed_count" INTEGER NOT NULL DEFAULT 0,
    "coverage" JSONB NOT NULL DEFAULT '{}',
    "error_summary" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_sync_runs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_sync_regions" (
    "run_id" UUID NOT NULL,
    "governorate_id" UUID NOT NULL,
    "status" "place_sync_regions_status" NOT NULL,
    "processed_count" INTEGER NOT NULL DEFAULT 0,
    "completed_at" TIMESTAMPTZ(6),

    CONSTRAINT "place_sync_regions_pkey" PRIMARY KEY ("run_id","governorate_id")
);

-- CreateTable
CREATE TABLE "place_sync_logs" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "run_id" UUID NOT NULL,
    "level" "place_sync_logs_level" NOT NULL,
    "code" VARCHAR(64) NOT NULL,
    "external_id" VARCHAR(160),
    "details" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_sync_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_sync_locks" (
    "lock_key" VARCHAR(200) NOT NULL,
    "token" UUID NOT NULL,
    "expires_at" TIMESTAMPTZ(6) NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_sync_locks_pkey" PRIMARY KEY ("lock_key")
);

-- CreateTable
CREATE TABLE "place_status_history" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "place_id" UUID NOT NULL,
    "run_id" UUID,
    "old_status" "operational_status",
    "new_status" "operational_status" NOT NULL,
    "reason" VARCHAR(500) NOT NULL,
    "evidence" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_status_history_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_eligibility_policies" (
    "country_id" UUID NOT NULL,
    "version" INTEGER NOT NULL,
    "rules" JSONB NOT NULL,
    "is_active" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_eligibility_policies_pkey" PRIMARY KEY ("country_id","version")
);

-- CreateTable
CREATE TABLE "place_suppressions" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "country_id" UUID NOT NULL,
    "source_id" VARCHAR(64),
    "object_type" VARCHAR(64),
    "external_id" VARCHAR(160),
    "place_id" UUID,
    "physical_fingerprint" CHAR(64),
    "policy_version" INTEGER NOT NULL,
    "reason" VARCHAR(500) NOT NULL,
    "evidence" JSONB NOT NULL DEFAULT '{}',
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_suppressions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_eligibility_history" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "place_id" UUID,
    "country_id" UUID NOT NULL,
    "policy_version" INTEGER NOT NULL,
    "previous_status" "eligibility_status",
    "new_status" "eligibility_status" NOT NULL,
    "reason" VARCHAR(500) NOT NULL,
    "evidence" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_eligibility_history_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "media_assets" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "storage_type" "media_assets_storage_type" NOT NULL,
    "owner_user_id" VARCHAR(128),
    "purpose" "media_assets_purpose" NOT NULL,
    "bucket" VARCHAR(255),
    "object_key" VARCHAR(512),
    "external_url" VARCHAR(2048),
    "mime_type" VARCHAR(100),
    "file_size" BIGINT,
    "width" INTEGER,
    "height" INTEGER,
    "content_hash" CHAR(64),
    "visibility" "media_assets_visibility" NOT NULL,
    "status" "media_assets_status" NOT NULL,
    "upload_expires_at" TIMESTAMPTZ(6),
    "verified_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "media_assets_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "media_provenance" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "media_asset_id" UUID NOT NULL,
    "provider" VARCHAR(64) NOT NULL,
    "provider_asset_id" VARCHAR(200),
    "source_url" VARCHAR(2048) NOT NULL,
    "license" VARCHAR(128),
    "license_url" VARCHAR(2048),
    "attribution" VARCHAR(1000),
    "rights_status" "media_provenance_rights_status" NOT NULL,
    "availability_status" "media_provenance_availability_status" NOT NULL,
    "rights_evidence" JSONB NOT NULL DEFAULT '{}',
    "checked_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "media_provenance_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_images" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "place_id" UUID NOT NULL,
    "media_asset_id" UUID NOT NULL,
    "image_role" "place_images_image_role" NOT NULL,
    "caption_en" VARCHAR(300),
    "caption_ar" VARCHAR(300),
    "sort_order" INTEGER NOT NULL DEFAULT 0,
    "identity_status" "place_images_identity_status" NOT NULL,
    "identity_evidence" JSONB NOT NULL DEFAULT '{}',
    "publication_status" "place_images_publication_status" NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_images_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "brand_assets" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "brand_id" UUID NOT NULL,
    "country_id" UUID,
    "locale" VARCHAR(35),
    "media_asset_id" UUID NOT NULL,
    "asset_type" "brand_assets_asset_type" NOT NULL,
    "identity_status" "brand_assets_identity_status" NOT NULL,
    "is_active" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "brand_assets_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_budgets" (
    "place_id" UUID NOT NULL,
    "budget_level" "place_budgets_budget_level" NOT NULL,
    "min_per_person" DECIMAL(12,2),
    "max_per_person" DECIMAL(12,2),
    "currency" CHAR(3) NOT NULL,
    "source" VARCHAR(64) NOT NULL,
    "evidence" JSONB NOT NULL DEFAULT '{}',
    "verified_at" TIMESTAMPTZ(6),
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_budgets_pkey" PRIMARY KEY ("place_id")
);

-- CreateTable
CREATE TABLE "place_prices" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "place_id" UUID NOT NULL,
    "label" VARCHAR(150) NOT NULL,
    "amount" DECIMAL(12,2) NOT NULL,
    "currency" CHAR(3) NOT NULL,
    "pricing_unit" "place_prices_pricing_unit" NOT NULL,
    "source" VARCHAR(64) NOT NULL,
    "evidence" JSONB NOT NULL DEFAULT '{}',
    "verified_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_prices_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_opening_days" (
    "place_id" UUID NOT NULL,
    "weekday" "weekday" NOT NULL,
    "day_status" "opening_day_status" NOT NULL,
    "source" VARCHAR(64) NOT NULL,
    "verified_at" TIMESTAMPTZ(6),
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_opening_days_pkey" PRIMARY KEY ("place_id","weekday")
);

-- CreateTable
CREATE TABLE "place_opening_intervals" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "place_id" UUID NOT NULL,
    "weekday" "weekday" NOT NULL,
    "opens_at" TIME(6) NOT NULL,
    "closes_at" TIME(6) NOT NULL,
    "closes_next_day" BOOLEAN NOT NULL DEFAULT false,

    CONSTRAINT "place_opening_intervals_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_opening_exceptions" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "place_id" UUID NOT NULL,
    "local_date" DATE NOT NULL,
    "day_status" "opening_day_status" NOT NULL,
    "reason" VARCHAR(200),
    "source" VARCHAR(64) NOT NULL,
    "verified_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_opening_exceptions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_exception_intervals" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "exception_id" UUID NOT NULL,
    "opens_at" TIME(6) NOT NULL,
    "closes_at" TIME(6) NOT NULL,
    "closes_next_day" BOOLEAN NOT NULL DEFAULT false,

    CONSTRAINT "place_exception_intervals_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_reviews" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "place_id" UUID NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,
    "rating" SMALLINT NOT NULL,
    "review_text" VARCHAR(2000),
    "moderation_status" "place_reviews_moderation_status" NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_reviews_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_rating_statistics" (
    "place_id" UUID NOT NULL,
    "rating_sum" BIGINT NOT NULL DEFAULT 0,
    "rating_count" INTEGER NOT NULL DEFAULT 0,
    "written_review_count" INTEGER NOT NULL DEFAULT 0,
    "one_star_count" INTEGER NOT NULL DEFAULT 0,
    "two_star_count" INTEGER NOT NULL DEFAULT 0,
    "three_star_count" INTEGER NOT NULL DEFAULT 0,
    "four_star_count" INTEGER NOT NULL DEFAULT 0,
    "five_star_count" INTEGER NOT NULL DEFAULT 0,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_rating_statistics_pkey" PRIMARY KEY ("place_id")
);

-- CreateTable
CREATE TABLE "place_external_ratings" (
    "place_id" UUID NOT NULL,
    "source_id" VARCHAR(64) NOT NULL,
    "average_rating" DECIMAL(4,2) NOT NULL,
    "rating_scale" SMALLINT NOT NULL,
    "rating_count" INTEGER NOT NULL,
    "source_url" VARCHAR(2048),
    "license" VARCHAR(128) NOT NULL,
    "attribution" VARCHAR(1000) NOT NULL,
    "verified_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "place_external_ratings_pkey" PRIMARY KEY ("place_id","source_id")
);

-- CreateTable
CREATE TABLE "place_review_reports" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "review_id" UUID NOT NULL,
    "reporter_id" VARCHAR(128) NOT NULL,
    "reason" "place_review_reports_reason" NOT NULL,
    "details" VARCHAR(1000),
    "status" "place_review_reports_status" NOT NULL,
    "resolved_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_review_reports_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "place_review_blocks" (
    "viewer_id" VARCHAR(128) NOT NULL,
    "author_id" VARCHAR(128) NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "place_review_blocks_pkey" PRIMARY KEY ("viewer_id","author_id")
);

-- CreateTable
CREATE TABLE "groups" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "owner_id" VARCHAR(128) NOT NULL,
    "name" VARCHAR(100) NOT NULL,
    "bio" VARCHAR(500),
    "profile_media_id" UUID,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "groups_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "group_members" (
    "group_id" UUID NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,
    "joined_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "group_members_pkey" PRIMARY KEY ("group_id","user_id")
);

-- CreateTable
CREATE TABLE "group_invitations" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "group_id" UUID NOT NULL,
    "invited_by_user_id" VARCHAR(128) NOT NULL,
    "invited_phone" VARCHAR(16) NOT NULL,
    "invitee_user_id" VARCHAR(128),
    "status" "group_invitations_status" NOT NULL,
    "expires_at" TIMESTAMPTZ(6) NOT NULL,
    "resolved_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "group_invitations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "outings" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "group_id" UUID,
    "created_by" VARCHAR(128) NOT NULL,
    "title" VARCHAR(100) NOT NULL,
    "outing_type" "outing_type" NOT NULL,
    "occasion" "outing_occasion" NOT NULL,
    "status" "outings_status" NOT NULL,
    "scheduled_at" TIMESTAMPTZ(6),
    "ends_at" TIMESTAMPTZ(6),
    "selected_place_id" UUID,
    "location_name" VARCHAR(200),
    "location_address" VARCHAR(1000),
    "location_area_name" VARCHAR(150),
    "location_category_id" VARCHAR(64),
    "location_latitude" DOUBLE PRECISION,
    "location_longitude" DOUBLE PRECISION,
    "cover_media_id" UUID,
    "current_round_number" INTEGER,
    "winning_option_id" UUID,
    "resolution_method" "outings_resolution_method",
    "resolved_at" TIMESTAMPTZ(6),
    "cancelled_at" TIMESTAMPTZ(6),
    "travel_input_version" INTEGER NOT NULL DEFAULT 1,
    "create_request_key" VARCHAR(128),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "outings_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "outing_participants" (
    "outing_id" UUID NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,
    "participation_source" "outing_participants_participation_source" NOT NULL,
    "invited_by_user_id" VARCHAR(128),
    "status" "outing_participants_status" NOT NULL,
    "invited_at" TIMESTAMPTZ(6),
    "accepted_at" TIMESTAMPTZ(6),
    "expires_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "outing_participants_pkey" PRIMARY KEY ("outing_id","user_id")
);

-- CreateTable
CREATE TABLE "outing_attendance" (
    "outing_id" UUID NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,
    "status" "outing_attendance_status" NOT NULL,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "outing_attendance_pkey" PRIMARY KEY ("outing_id","user_id")
);

-- CreateTable
CREATE TABLE "outing_arrivals" (
    "outing_id" UUID NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,
    "verification_method" "outing_arrivals_verification_method" NOT NULL,
    "verification_distance" DOUBLE PRECISION,
    "location_accuracy" DOUBLE PRECISION,
    "arrived_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "outing_arrivals_pkey" PRIMARY KEY ("outing_id","user_id")
);

-- CreateTable
CREATE TABLE "saved_outings" (
    "user_id" VARCHAR(128) NOT NULL,
    "outing_id" UUID NOT NULL,
    "saved_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "saved_outings_pkey" PRIMARY KEY ("user_id","outing_id")
);

-- CreateTable
CREATE TABLE "outing_vote_options" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "outing_id" UUID NOT NULL,
    "place_id" UUID,
    "snapshot_name" VARCHAR(200) NOT NULL,
    "snapshot_area" VARCHAR(150),
    "snapshot_address" VARCHAR(1000),
    "category_id" VARCHAR(64),
    "latitude" DOUBLE PRECISION,
    "longitude" DOUBLE PRECISION,
    "cover_media_id" UUID,
    "sort_order" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "outing_vote_options_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "outing_voting_rounds" (
    "outing_id" UUID NOT NULL,
    "round_number" INTEGER NOT NULL,
    "status" "outing_voting_rounds_status" NOT NULL,
    "starts_at" TIMESTAMPTZ(6) NOT NULL,
    "ends_at" TIMESTAMPTZ(6) NOT NULL,
    "closed_at" TIMESTAMPTZ(6),
    "close_reason" "outing_voting_rounds_close_reason",
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "outing_voting_rounds_pkey" PRIMARY KEY ("outing_id","round_number")
);

-- CreateTable
CREATE TABLE "outing_voting_round_options" (
    "outing_id" UUID NOT NULL,
    "round_number" INTEGER NOT NULL,
    "option_id" UUID NOT NULL,

    CONSTRAINT "outing_voting_round_options_pkey" PRIMARY KEY ("outing_id","round_number","option_id")
);

-- CreateTable
CREATE TABLE "outing_votes" (
    "outing_id" UUID NOT NULL,
    "round_number" INTEGER NOT NULL,
    "option_id" UUID NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "outing_votes_pkey" PRIMARY KEY ("outing_id","round_number","option_id","user_id")
);

-- CreateTable
CREATE TABLE "outing_drafts" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "user_id" VARCHAR(128) NOT NULL,
    "group_id" UUID,
    "title" VARCHAR(100),
    "outing_type" "outing_type" NOT NULL,
    "occasion" "outing_occasion" NOT NULL,
    "scheduled_at" TIMESTAMPTZ(6),
    "ends_at" TIMESTAMPTZ(6),
    "voting_enabled" BOOLEAN NOT NULL DEFAULT false,
    "vote_deadline" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "outing_drafts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "outing_draft_guests" (
    "draft_id" UUID NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,

    CONSTRAINT "outing_draft_guests_pkey" PRIMARY KEY ("draft_id","user_id")
);

-- CreateTable
CREATE TABLE "outing_draft_places" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "draft_id" UUID NOT NULL,
    "place_id" UUID,
    "location_name" VARCHAR(200) NOT NULL,
    "location_address" VARCHAR(1000),
    "category_id" VARCHAR(64),
    "latitude" DOUBLE PRECISION,
    "longitude" DOUBLE PRECISION,
    "sort_order" INTEGER NOT NULL DEFAULT 0,

    CONSTRAINT "outing_draft_places_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "saved_places" (
    "user_id" VARCHAR(128) NOT NULL,
    "place_id" UUID NOT NULL,
    "preferred_transport_mode" "transportation_mode",
    "saved_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "saved_places_pkey" PRIMARY KEY ("user_id","place_id")
);

-- CreateTable
CREATE TABLE "saved_locations" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "user_id" VARCHAR(128) NOT NULL,
    "name" VARCHAR(100) NOT NULL,
    "location_type" "saved_locations_location_type" NOT NULL,
    "place_id" UUID,
    "latitude" DOUBLE PRECISION NOT NULL,
    "longitude" DOUBLE PRECISION NOT NULL,
    "approximate_area" VARCHAR(150),
    "address" VARCHAR(1000),
    "preferred_transport_mode" "transportation_mode",
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "saved_locations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "default_starting_locations" (
    "user_id" VARCHAR(128) NOT NULL,
    "saved_location_id" UUID,
    "saved_place_id" UUID,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "default_starting_locations_pkey" PRIMARY KEY ("user_id")
);

-- CreateTable
CREATE TABLE "starting_location_overrides" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "user_id" VARCHAR(128) NOT NULL,
    "meetup_session_id" UUID,
    "outing_id" UUID,
    "source_type" "starting_location_overrides_source_type" NOT NULL,
    "saved_location_id" UUID,
    "saved_place_id" UUID,
    "latitude" DOUBLE PRECISION,
    "longitude" DOUBLE PRECISION,
    "transport_mode" "transportation_mode",
    "consent_policy_version" VARCHAR(64),
    "expires_at" TIMESTAMPTZ(6) NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "starting_location_overrides_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "user_location_privacy" (
    "user_id" VARCHAR(128) NOT NULL,
    "default_visibility" "location_visibility" NOT NULL DEFAULT 'approximate',
    "automatic_routing_usage" BOOLEAN NOT NULL DEFAULT false,
    "consent_at" TIMESTAMPTZ(6),
    "consent_policy_version" VARCHAR(64),
    "authorization_revision" UUID NOT NULL DEFAULT gen_random_uuid(),
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "user_location_privacy_pkey" PRIMARY KEY ("user_id")
);

-- CreateTable
CREATE TABLE "group_location_privacy_overrides" (
    "user_id" VARCHAR(128) NOT NULL,
    "group_id" UUID NOT NULL,
    "visibility_override" "location_visibility" NOT NULL,
    "routing_usage_override" BOOLEAN,
    "consent_at" TIMESTAMPTZ(6),
    "policy_version" VARCHAR(64),
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "group_location_privacy_overrides_pkey" PRIMARY KEY ("user_id","group_id")
);

-- CreateTable
CREATE TABLE "meetup_sessions" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "session_type" "meetup_sessions_session_type" NOT NULL,
    "group_id" UUID,
    "outing_id" UUID,
    "created_by_user_id" VARCHAR(128) NOT NULL,
    "status" "meetup_sessions_status" NOT NULL,
    "input_version" INTEGER NOT NULL DEFAULT 1,
    "input_fingerprint" CHAR(64),
    "expires_at" TIMESTAMPTZ(6) NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "meetup_sessions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "meetup_participants" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "meetup_session_id" UUID NOT NULL,
    "participant_type" "meetup_participants_participant_type" NOT NULL,
    "user_id" VARCHAR(128),
    "display_name" VARCHAR(100),
    "participation_status" "meetup_participants_participation_status" NOT NULL,
    "location_status" "meetup_participants_location_status" NOT NULL,
    "manual_latitude" DOUBLE PRECISION,
    "manual_longitude" DOUBLE PRECISION,
    "transport_mode" "transportation_mode",
    "location_expires_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "meetup_participants_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "meetup_location_requests" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "participant_id" UUID NOT NULL,
    "requested_by" VARCHAR(128) NOT NULL,
    "status" "meetup_location_requests_status" NOT NULL,
    "expires_at" TIMESTAMPTZ(6) NOT NULL,
    "responded_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "meetup_location_requests_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "meetup_preferences" (
    "meetup_session_id" UUID NOT NULL,
    "country_id" UUID NOT NULL,
    "optimization_mode" "meetup_preferences_optimization_mode" NOT NULL DEFAULT 'balanced',
    "minimum_rating" DECIMAL(2,1),
    "require_open_at_time" BOOLEAN NOT NULL DEFAULT false,
    "planned_meetup_at" TIMESTAMPTZ(6),
    "prioritize_top_rated" BOOLEAN NOT NULL DEFAULT false,
    "prioritize_low_budget" BOOLEAN NOT NULL DEFAULT false,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "meetup_preferences_pkey" PRIMARY KEY ("meetup_session_id")
);

-- CreateTable
CREATE TABLE "meetup_preference_governorates" (
    "meetup_session_id" UUID NOT NULL,
    "governorate_id" UUID NOT NULL,

    CONSTRAINT "meetup_preference_governorates_pkey" PRIMARY KEY ("meetup_session_id","governorate_id")
);

-- CreateTable
CREATE TABLE "meetup_preference_categories" (
    "meetup_session_id" UUID NOT NULL,
    "category_id" VARCHAR(64) NOT NULL,

    CONSTRAINT "meetup_preference_categories_pkey" PRIMARY KEY ("meetup_session_id","category_id")
);

-- CreateTable
CREATE TABLE "meetup_preference_budgets" (
    "meetup_session_id" UUID NOT NULL,
    "budget_level" "meetup_preference_budgets_budget_level" NOT NULL,

    CONSTRAINT "meetup_preference_budgets_pkey" PRIMARY KEY ("meetup_session_id","budget_level")
);

-- CreateTable
CREATE TABLE "meetup_calculations" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "meetup_session_id" UUID NOT NULL,
    "input_version" INTEGER NOT NULL,
    "attempt" INTEGER NOT NULL,
    "input_fingerprint" CHAR(64) NOT NULL,
    "status" "meetup_calculations_status" NOT NULL,
    "routing_engine" VARCHAR(32) NOT NULL DEFAULT 'valhalla',
    "routing_graph_version" VARCHAR(128),
    "optimization_policy_version" VARCHAR(64) NOT NULL,
    "intended_participant_count" INTEGER NOT NULL,
    "included_participant_count" INTEGER NOT NULL,
    "unavailable_participant_count" INTEGER NOT NULL,
    "candidate_count" INTEGER NOT NULL DEFAULT 0,
    "expansion_iterations" INTEGER NOT NULL DEFAULT 0,
    "shared_area" geometry(MultiPolygon,4326),
    "failure_code" VARCHAR(64),
    "started_at" TIMESTAMPTZ(6),
    "completed_at" TIMESTAMPTZ(6),
    "expires_at" TIMESTAMPTZ(6) NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "meetup_calculations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "meetup_calculation_participants" (
    "calculation_id" UUID NOT NULL,
    "participant_id" UUID NOT NULL,
    "transport_mode" "transportation_mode" NOT NULL,
    "input_fingerprint" CHAR(64) NOT NULL,
    "authorization_revision" UUID,
    "routing_status" "meetup_calculation_participants_routing_status" NOT NULL,

    CONSTRAINT "meetup_calculation_participants_pkey" PRIMARY KEY ("calculation_id","participant_id")
);

-- CreateTable
CREATE TABLE "meetup_calculation_candidates" (
    "calculation_id" UUID NOT NULL,
    "place_id" UUID NOT NULL,
    "routing_status" "meetup_calculation_candidates_routing_status" NOT NULL,
    "candidate_order" INTEGER NOT NULL,

    CONSTRAINT "meetup_calculation_candidates_pkey" PRIMARY KEY ("calculation_id","place_id")
);

-- CreateTable
CREATE TABLE "meetup_recommendations" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "calculation_id" UUID NOT NULL,
    "place_id" UUID NOT NULL,
    "rank" INTEGER NOT NULL,
    "average_duration_seconds" DOUBLE PRECISION NOT NULL,
    "minimum_duration_seconds" INTEGER NOT NULL,
    "maximum_duration_seconds" INTEGER NOT NULL,
    "total_duration_seconds" BIGINT NOT NULL,
    "total_distance_meters" DOUBLE PRECISION NOT NULL,
    "duration_spread_seconds" INTEGER NOT NULL,
    "fairness_score" DOUBLE PRECISION NOT NULL,
    "match_score" DOUBLE PRECISION NOT NULL,
    "bayesian_rating" DOUBLE PRECISION,
    "ranking_details" JSONB,
    "explanation_codes" VARCHAR(64)[] NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "meetup_recommendations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "meetup_travel_estimates" (
    "recommendation_id" UUID NOT NULL,
    "participant_id" UUID NOT NULL,
    "transport_mode" "transportation_mode" NOT NULL,
    "route_status" "meetup_travel_estimates_route_status" NOT NULL,
    "duration_seconds" INTEGER,
    "distance_meters" DOUBLE PRECISION,

    CONSTRAINT "meetup_travel_estimates_pkey" PRIMARY KEY ("recommendation_id","participant_id")
);

-- CreateTable
CREATE TABLE "meetup_discovery_searches" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "meetup_session_id" UUID NOT NULL,
    "requester_id" VARCHAR(128) NOT NULL,
    "request_key" VARCHAR(128) NOT NULL,
    "input_version" INTEGER NOT NULL,
    "configuration_fingerprint" CHAR(64) NOT NULL,
    "random_seed" UUID NOT NULL,
    "scan_cursor" UUID,
    "configuration_snapshot" JSONB NOT NULL,
    "status" "meetup_discovery_searches_status" NOT NULL,
    "expires_at" TIMESTAMPTZ(6) NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "meetup_discovery_searches_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "meetup_discovery_batches" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "search_id" UUID NOT NULL,
    "calculation_id" UUID,
    "previous_batch_id" UUID,
    "request_key" VARCHAR(128) NOT NULL,
    "sequence" INTEGER NOT NULL,
    "status" "meetup_discovery_batches_status" NOT NULL,
    "stage" VARCHAR(64),
    "candidate_count" INTEGER NOT NULL DEFAULT 0,
    "routed_count" INTEGER NOT NULL DEFAULT 0,
    "lease_token" UUID,
    "lease_expires_at" TIMESTAMPTZ(6),
    "finished_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "meetup_discovery_batches_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "meetup_discovery_results" (
    "search_id" UUID NOT NULL,
    "batch_id" UUID NOT NULL,
    "place_id" UUID NOT NULL,
    "recommendation_id" UUID NOT NULL,
    "position" INTEGER NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "meetup_discovery_results_pkey" PRIMARY KEY ("search_id","place_id")
);

-- CreateTable
CREATE TABLE "chat_messages" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "outing_id" UUID NOT NULL,
    "sender_id" VARCHAR(128) NOT NULL,
    "client_message_id" UUID NOT NULL,
    "text" VARCHAR(2000),
    "sent_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "edited_at" TIMESTAMPTZ(6),
    "deleted_at" TIMESTAMPTZ(6),
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "chat_messages_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "chat_reads" (
    "outing_id" UUID NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,
    "last_read_message_id" UUID,
    "last_read_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "chat_reads_pkey" PRIMARY KEY ("outing_id","user_id")
);

-- CreateTable
CREATE TABLE "notifications" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "user_id" VARCHAR(128) NOT NULL,
    "type" VARCHAR(64) NOT NULL,
    "title" VARCHAR(200),
    "body" VARCHAR(500) NOT NULL,
    "group_id" UUID,
    "outing_id" UUID,
    "event_key" VARCHAR(191) NOT NULL,
    "action_required" BOOLEAN NOT NULL DEFAULT false,
    "read_at" TIMESTAMPTZ(6),
    "data" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "notifications_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "notification_events" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "event_key" VARCHAR(191) NOT NULL,
    "event_type" VARCHAR(64) NOT NULL,
    "channel" "notification_events_channel" NOT NULL,
    "recipient_user_id" VARCHAR(128),
    "recipient_phone" VARCHAR(16),
    "group_id" UUID,
    "outing_id" UUID,
    "group_invitation_id" UUID,
    "status" "notification_events_status" NOT NULL,
    "payload" JSONB NOT NULL,
    "attempts" SMALLINT NOT NULL DEFAULT 0,
    "max_attempts" SMALLINT NOT NULL DEFAULT 5,
    "next_attempt_at" TIMESTAMPTZ(6) NOT NULL,
    "lease_token" UUID,
    "lease_expires_at" TIMESTAMPTZ(6),
    "last_error" VARCHAR(1000),
    "sent_at" TIMESTAMPTZ(6),
    "expires_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "notification_events_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "notification_delivery_logs" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "event_id" UUID NOT NULL,
    "provider" VARCHAR(64) NOT NULL,
    "provider_message_id" VARCHAR(160),
    "status" "notification_delivery_logs_status" NOT NULL,
    "response" JSONB,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "notification_delivery_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "departure_reminders" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "outing_id" UUID NOT NULL,
    "user_id" VARCHAR(128) NOT NULL,
    "transport_mode" "transportation_mode" NOT NULL,
    "duration_seconds" INTEGER NOT NULL,
    "preparation_minutes" SMALLINT NOT NULL,
    "scheduled_send_at" TIMESTAMPTZ(6) NOT NULL,
    "travel_input_version" INTEGER NOT NULL,
    "input_fingerprint" CHAR(64) NOT NULL,
    "deduplication_key" CHAR(64) NOT NULL,
    "status" "departure_reminders_status" NOT NULL,
    "notification_event_id" UUID,
    "sent_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "departure_reminders_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "account_deletions" (
    "account_key" CHAR(64) NOT NULL,
    "firebase_uid" VARCHAR(128),
    "status" "account_deletions_status" NOT NULL,
    "requested_at" TIMESTAMPTZ(6) NOT NULL,
    "firebase_disabled_at" TIMESTAMPTZ(6),
    "database_deleted_at" TIMESTAMPTZ(6),
    "firebase_deleted_at" TIMESTAMPTZ(6),
    "media_deleted_at" TIMESTAMPTZ(6),
    "completed_at" TIMESTAMPTZ(6),
    "retry_after" TIMESTAMPTZ(6),
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "last_error_code" VARCHAR(64),

    CONSTRAINT "account_deletions_pkey" PRIMARY KEY ("account_key")
);

-- CreateTable
CREATE TABLE "account_deletion_media" (
    "account_key" CHAR(64) NOT NULL,
    "bucket" VARCHAR(255) NOT NULL,
    "object_key" VARCHAR(512) NOT NULL,
    "status" "account_deletion_media_status" NOT NULL,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "purge_after" TIMESTAMPTZ(6) NOT NULL,
    "deleted_at" TIMESTAMPTZ(6),

    CONSTRAINT "account_deletion_media_pkey" PRIMARY KEY ("account_key","bucket","object_key")
);

-- CreateTable
CREATE TABLE "catalog_state" (
    "catalog_key" VARCHAR(64) NOT NULL,
    "generation_id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "revision" BIGINT NOT NULL DEFAULT 0,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "catalog_state_pkey" PRIMARY KEY ("catalog_key")
);

-- CreateTable
CREATE TABLE "catalog_changes" (
    "id" BIGINT GENERATED BY DEFAULT AS IDENTITY NOT NULL,
    "generation_id" UUID NOT NULL,
    "revision" BIGINT NOT NULL,
    "entity_type" "catalog_changes_entity_type" NOT NULL,
    "entity_id" VARCHAR(160) NOT NULL,
    "operation" "catalog_changes_operation" NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "catalog_changes_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "users_phone_key" ON "users"("phone");

-- CreateIndex
CREATE UNIQUE INDEX "user_fcm_tokens_token_key" ON "user_fcm_tokens"("token");

-- CreateIndex
CREATE INDEX "user_fcm_tokens_user_id_idx" ON "user_fcm_tokens"("user_id");

-- CreateIndex
CREATE UNIQUE INDEX "password_recoveries_proof_hash_key" ON "password_recoveries"("proof_hash");

-- CreateIndex
CREATE UNIQUE INDEX "password_recoveries_reset_hash_key" ON "password_recoveries"("reset_hash");

-- CreateIndex
CREATE INDEX "password_recoveries_expires_at_idx" ON "password_recoveries"("expires_at");

-- CreateIndex
CREATE INDEX "password_recoveries_user_id_idx" ON "password_recoveries"("user_id");

-- CreateIndex
CREATE INDEX "password_recovery_limits_expires_at_idx" ON "password_recovery_limits"("expires_at");

-- CreateIndex
CREATE UNIQUE INDEX "countries_iso2_key" ON "countries"("iso2");

-- CreateIndex
CREATE UNIQUE INDEX "countries_iso3_key" ON "countries"("iso3");

-- CreateIndex
CREATE INDEX "countries_boundary_idx" ON "countries" USING GIST ("boundary" gist_geometry_ops_2d);

-- CreateIndex
CREATE INDEX "governorates_country_id_status_idx" ON "governorates"("country_id", "status");

-- CreateIndex
CREATE INDEX "governorates_boundary_idx" ON "governorates" USING GIST ("boundary" gist_geometry_ops_2d);

-- CreateIndex
CREATE UNIQUE INDEX "governorates_country_id_normalized_name_key" ON "governorates"("country_id", "normalized_name");

-- CreateIndex
CREATE UNIQUE INDEX "governorates_country_id_administrative_code_key" ON "governorates"("country_id", "administrative_code");

-- CreateIndex
CREATE INDEX "areas_governorate_id_status_idx" ON "areas"("governorate_id", "status");

-- CreateIndex
CREATE INDEX "areas_boundary_idx" ON "areas" USING GIST ("boundary" gist_geometry_ops_2d);

-- CreateIndex
CREATE UNIQUE INDEX "areas_governorate_id_normalized_name_key" ON "areas"("governorate_id", "normalized_name");

-- CreateIndex
CREATE UNIQUE INDEX "brands_identity_key_key" ON "brands"("identity_key");

-- CreateIndex
CREATE INDEX "places_area_id_category_id_idx" ON "places"("area_id", "category_id");

-- CreateIndex
CREATE INDEX "places_brand_id_area_id_idx" ON "places"("brand_id", "area_id");

-- CreateIndex
CREATE INDEX "places_normalized_name_idx" ON "places"("normalized_name");

-- CreateIndex
CREATE INDEX "places_publication_status_eligibility_status_operational_st_idx" ON "places"("publication_status", "eligibility_status", "operational_status");

-- CreateIndex
CREATE INDEX "places_updated_at_id_idx" ON "places"("updated_at", "id");

-- CreateIndex
CREATE INDEX "places_location_idx" ON "places" USING GIST ("location" gist_geometry_ops_2d);

-- CreateIndex
CREATE INDEX "place_sources_place_id_idx" ON "place_sources"("place_id");

-- CreateIndex
CREATE INDEX "place_sources_source_id_last_seen_at_idx" ON "place_sources"("source_id", "last_seen_at");

-- CreateIndex
CREATE UNIQUE INDEX "place_import_candidates_run_id_source_id_object_type_extern_key" ON "place_import_candidates"("run_id", "source_id", "object_type", "external_id");

-- CreateIndex
CREATE UNIQUE INDEX "place_sync_locks_token_key" ON "place_sync_locks"("token");

-- CreateIndex
CREATE UNIQUE INDEX "media_assets_bucket_object_key_key" ON "media_assets"("bucket", "object_key");

-- CreateIndex
CREATE UNIQUE INDEX "media_provenance_provider_provider_asset_id_key" ON "media_provenance"("provider", "provider_asset_id");

-- CreateIndex
CREATE UNIQUE INDEX "place_images_place_id_media_asset_id_key" ON "place_images"("place_id", "media_asset_id");

-- CreateIndex
CREATE UNIQUE INDEX "place_opening_exceptions_place_id_local_date_key" ON "place_opening_exceptions"("place_id", "local_date");

-- CreateIndex
CREATE UNIQUE INDEX "place_reviews_place_id_user_id_key" ON "place_reviews"("place_id", "user_id");

-- CreateIndex
CREATE UNIQUE INDEX "place_review_reports_review_id_reporter_id_key" ON "place_review_reports"("review_id", "reporter_id");

-- CreateIndex
CREATE INDEX "group_members_user_id_group_id_idx" ON "group_members"("user_id", "group_id");

-- CreateIndex
CREATE INDEX "group_invitations_invited_phone_status_idx" ON "group_invitations"("invited_phone", "status");

-- CreateIndex
CREATE INDEX "group_invitations_group_id_status_idx" ON "group_invitations"("group_id", "status");

-- CreateIndex
CREATE INDEX "outings_group_id_status_scheduled_at_idx" ON "outings"("group_id", "status", "scheduled_at");

-- CreateIndex
CREATE INDEX "outings_created_by_created_at_idx" ON "outings"("created_by", "created_at");

-- CreateIndex
CREATE UNIQUE INDEX "outings_created_by_create_request_key_key" ON "outings"("created_by", "create_request_key");

-- CreateIndex
CREATE INDEX "outing_participants_user_id_status_idx" ON "outing_participants"("user_id", "status");

-- CreateIndex
CREATE UNIQUE INDEX "outing_vote_options_id_outing_id_key" ON "outing_vote_options"("id", "outing_id");

-- CreateIndex
CREATE UNIQUE INDEX "outing_vote_options_outing_id_place_id_key" ON "outing_vote_options"("outing_id", "place_id");

-- CreateIndex
CREATE UNIQUE INDEX "saved_locations_user_id_id_key" ON "saved_locations"("user_id", "id");

-- CreateIndex
CREATE INDEX "meetup_sessions_group_id_status_idx" ON "meetup_sessions"("group_id", "status");

-- CreateIndex
CREATE INDEX "meetup_sessions_expires_at_idx" ON "meetup_sessions"("expires_at");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_participants_meetup_session_id_user_id_key" ON "meetup_participants"("meetup_session_id", "user_id");

-- CreateIndex
CREATE INDEX "meetup_calculations_status_expires_at_idx" ON "meetup_calculations"("status", "expires_at");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_calculations_meetup_session_id_input_version_attempt_key" ON "meetup_calculations"("meetup_session_id", "input_version", "attempt");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_recommendations_calculation_id_place_id_key" ON "meetup_recommendations"("calculation_id", "place_id");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_recommendations_calculation_id_rank_key" ON "meetup_recommendations"("calculation_id", "rank");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_recommendations_id_place_id_key" ON "meetup_recommendations"("id", "place_id");

-- CreateIndex
CREATE INDEX "meetup_discovery_searches_status_expires_at_idx" ON "meetup_discovery_searches"("status", "expires_at");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_discovery_searches_meetup_session_id_requester_id_re_key" ON "meetup_discovery_searches"("meetup_session_id", "requester_id", "request_key");

-- CreateIndex
CREATE INDEX "meetup_discovery_batches_status_lease_expires_at_idx" ON "meetup_discovery_batches"("status", "lease_expires_at");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_discovery_batches_search_id_sequence_key" ON "meetup_discovery_batches"("search_id", "sequence");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_discovery_batches_search_id_request_key_key" ON "meetup_discovery_batches"("search_id", "request_key");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_discovery_batches_search_id_id_key" ON "meetup_discovery_batches"("search_id", "id");

-- CreateIndex
CREATE UNIQUE INDEX "meetup_discovery_results_search_id_position_key" ON "meetup_discovery_results"("search_id", "position");

-- CreateIndex
CREATE INDEX "chat_messages_outing_id_sent_at_id_idx" ON "chat_messages"("outing_id", "sent_at" DESC, "id" DESC);

-- CreateIndex
CREATE UNIQUE INDEX "chat_messages_outing_id_sender_id_client_message_id_key" ON "chat_messages"("outing_id", "sender_id", "client_message_id");

-- CreateIndex
CREATE UNIQUE INDEX "chat_messages_outing_id_id_key" ON "chat_messages"("outing_id", "id");

-- CreateIndex
CREATE UNIQUE INDEX "notifications_event_key_key" ON "notifications"("event_key");

-- CreateIndex
CREATE INDEX "notifications_user_id_created_at_idx" ON "notifications"("user_id", "created_at" DESC);

-- CreateIndex
CREATE INDEX "notifications_user_id_read_at_idx" ON "notifications"("user_id", "read_at");

-- CreateIndex
CREATE UNIQUE INDEX "notification_events_event_key_key" ON "notification_events"("event_key");

-- CreateIndex
CREATE INDEX "notification_events_status_next_attempt_at_idx" ON "notification_events"("status", "next_attempt_at");

-- CreateIndex
CREATE INDEX "notification_events_recipient_user_id_idx" ON "notification_events"("recipient_user_id");

-- CreateIndex
CREATE INDEX "notification_events_status_lease_expires_at_idx" ON "notification_events"("status", "lease_expires_at");

-- CreateIndex
CREATE UNIQUE INDEX "departure_reminders_deduplication_key_key" ON "departure_reminders"("deduplication_key");

-- CreateIndex
CREATE INDEX "departure_reminders_status_scheduled_send_at_idx" ON "departure_reminders"("status", "scheduled_send_at");

-- CreateIndex
CREATE UNIQUE INDEX "departure_reminders_outing_id_user_id_key" ON "departure_reminders"("outing_id", "user_id");

-- CreateIndex
CREATE INDEX "catalog_changes_generation_id_revision_id_idx" ON "catalog_changes"("generation_id", "revision", "id");

-- AddForeignKey
ALTER TABLE "users" ADD CONSTRAINT "users_profile_media_id_fkey" FOREIGN KEY ("profile_media_id") REFERENCES "media_assets"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "users" ADD CONSTRAINT "users_default_country_id_fkey" FOREIGN KEY ("default_country_id") REFERENCES "countries"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "user_notification_preferences" ADD CONSTRAINT "user_notification_preferences_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "user_fcm_tokens" ADD CONSTRAINT "user_fcm_tokens_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "password_recoveries" ADD CONSTRAINT "password_recoveries_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "governorates" ADD CONSTRAINT "governorates_country_id_fkey" FOREIGN KEY ("country_id") REFERENCES "countries"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "areas" ADD CONSTRAINT "areas_governorate_id_fkey" FOREIGN KEY ("governorate_id") REFERENCES "governorates"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "governorate_aliases" ADD CONSTRAINT "governorate_aliases_governorate_id_fkey" FOREIGN KEY ("governorate_id") REFERENCES "governorates"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "area_aliases" ADD CONSTRAINT "area_aliases_area_id_fkey" FOREIGN KEY ("area_id") REFERENCES "areas"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "governorate_sources" ADD CONSTRAINT "governorate_sources_governorate_id_fkey" FOREIGN KEY ("governorate_id") REFERENCES "governorates"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "area_sources" ADD CONSTRAINT "area_sources_area_id_fkey" FOREIGN KEY ("area_id") REFERENCES "areas"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_categories" ADD CONSTRAINT "place_categories_category_group_id_fkey" FOREIGN KEY ("category_group_id") REFERENCES "category_groups"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_vibes" ADD CONSTRAINT "place_vibes_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_vibes" ADD CONSTRAINT "place_vibes_vibe_id_fkey" FOREIGN KEY ("vibe_id") REFERENCES "vibes"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "brand_aliases" ADD CONSTRAINT "brand_aliases_brand_id_fkey" FOREIGN KEY ("brand_id") REFERENCES "brands"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "brand_sources" ADD CONSTRAINT "brand_sources_brand_id_fkey" FOREIGN KEY ("brand_id") REFERENCES "brands"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "brand_markets" ADD CONSTRAINT "brand_markets_brand_id_fkey" FOREIGN KEY ("brand_id") REFERENCES "brands"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "brand_markets" ADD CONSTRAINT "brand_markets_country_id_fkey" FOREIGN KEY ("country_id") REFERENCES "countries"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "brand_category_defaults" ADD CONSTRAINT "brand_category_defaults_brand_id_fkey" FOREIGN KEY ("brand_id") REFERENCES "brands"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "brand_category_defaults" ADD CONSTRAINT "brand_category_defaults_category_id_fkey" FOREIGN KEY ("category_id") REFERENCES "place_categories"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "places" ADD CONSTRAINT "places_area_id_fkey" FOREIGN KEY ("area_id") REFERENCES "areas"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "places" ADD CONSTRAINT "places_brand_id_fkey" FOREIGN KEY ("brand_id") REFERENCES "brands"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "places" ADD CONSTRAINT "places_category_id_fkey" FOREIGN KEY ("category_id") REFERENCES "place_categories"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_sources" ADD CONSTRAINT "place_sources_source_id_fkey" FOREIGN KEY ("source_id") REFERENCES "data_sources"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_sources" ADD CONSTRAINT "place_sources_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_import_candidates" ADD CONSTRAINT "place_import_candidates_run_id_fkey" FOREIGN KEY ("run_id") REFERENCES "place_sync_runs"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_import_candidates" ADD CONSTRAINT "place_import_candidates_source_id_fkey" FOREIGN KEY ("source_id") REFERENCES "data_sources"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_import_candidates" ADD CONSTRAINT "place_import_candidates_matched_place_id_fkey" FOREIGN KEY ("matched_place_id") REFERENCES "places"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_import_candidates" ADD CONSTRAINT "place_import_candidates_matched_area_id_fkey" FOREIGN KEY ("matched_area_id") REFERENCES "areas"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_sync_runs" ADD CONSTRAINT "place_sync_runs_source_id_fkey" FOREIGN KEY ("source_id") REFERENCES "data_sources"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_sync_runs" ADD CONSTRAINT "place_sync_runs_country_id_fkey" FOREIGN KEY ("country_id") REFERENCES "countries"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_sync_regions" ADD CONSTRAINT "place_sync_regions_run_id_fkey" FOREIGN KEY ("run_id") REFERENCES "place_sync_runs"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_sync_regions" ADD CONSTRAINT "place_sync_regions_governorate_id_fkey" FOREIGN KEY ("governorate_id") REFERENCES "governorates"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_sync_logs" ADD CONSTRAINT "place_sync_logs_run_id_fkey" FOREIGN KEY ("run_id") REFERENCES "place_sync_runs"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_status_history" ADD CONSTRAINT "place_status_history_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_status_history" ADD CONSTRAINT "place_status_history_run_id_fkey" FOREIGN KEY ("run_id") REFERENCES "place_sync_runs"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_eligibility_policies" ADD CONSTRAINT "place_eligibility_policies_country_id_fkey" FOREIGN KEY ("country_id") REFERENCES "countries"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_suppressions" ADD CONSTRAINT "place_suppressions_country_id_fkey" FOREIGN KEY ("country_id") REFERENCES "countries"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_suppressions" ADD CONSTRAINT "place_suppressions_source_id_fkey" FOREIGN KEY ("source_id") REFERENCES "data_sources"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_suppressions" ADD CONSTRAINT "place_suppressions_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_suppressions" ADD CONSTRAINT "place_suppressions_country_id_policy_version_fkey" FOREIGN KEY ("country_id", "policy_version") REFERENCES "place_eligibility_policies"("country_id", "version") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_eligibility_history" ADD CONSTRAINT "place_eligibility_history_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_eligibility_history" ADD CONSTRAINT "place_eligibility_history_country_id_fkey" FOREIGN KEY ("country_id") REFERENCES "countries"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_eligibility_history" ADD CONSTRAINT "place_eligibility_history_country_id_policy_version_fkey" FOREIGN KEY ("country_id", "policy_version") REFERENCES "place_eligibility_policies"("country_id", "version") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "media_assets" ADD CONSTRAINT "media_assets_owner_user_id_fkey" FOREIGN KEY ("owner_user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "media_provenance" ADD CONSTRAINT "media_provenance_media_asset_id_fkey" FOREIGN KEY ("media_asset_id") REFERENCES "media_assets"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_images" ADD CONSTRAINT "place_images_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_images" ADD CONSTRAINT "place_images_media_asset_id_fkey" FOREIGN KEY ("media_asset_id") REFERENCES "media_assets"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "brand_assets" ADD CONSTRAINT "brand_assets_brand_id_fkey" FOREIGN KEY ("brand_id") REFERENCES "brands"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "brand_assets" ADD CONSTRAINT "brand_assets_country_id_fkey" FOREIGN KEY ("country_id") REFERENCES "countries"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "brand_assets" ADD CONSTRAINT "brand_assets_media_asset_id_fkey" FOREIGN KEY ("media_asset_id") REFERENCES "media_assets"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_budgets" ADD CONSTRAINT "place_budgets_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_prices" ADD CONSTRAINT "place_prices_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_opening_days" ADD CONSTRAINT "place_opening_days_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_opening_intervals" ADD CONSTRAINT "place_opening_intervals_place_id_weekday_fkey" FOREIGN KEY ("place_id", "weekday") REFERENCES "place_opening_days"("place_id", "weekday") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_opening_exceptions" ADD CONSTRAINT "place_opening_exceptions_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_exception_intervals" ADD CONSTRAINT "place_exception_intervals_exception_id_fkey" FOREIGN KEY ("exception_id") REFERENCES "place_opening_exceptions"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_reviews" ADD CONSTRAINT "place_reviews_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_reviews" ADD CONSTRAINT "place_reviews_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_rating_statistics" ADD CONSTRAINT "place_rating_statistics_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_external_ratings" ADD CONSTRAINT "place_external_ratings_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_external_ratings" ADD CONSTRAINT "place_external_ratings_source_id_fkey" FOREIGN KEY ("source_id") REFERENCES "data_sources"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_review_reports" ADD CONSTRAINT "place_review_reports_review_id_fkey" FOREIGN KEY ("review_id") REFERENCES "place_reviews"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_review_reports" ADD CONSTRAINT "place_review_reports_reporter_id_fkey" FOREIGN KEY ("reporter_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_review_blocks" ADD CONSTRAINT "place_review_blocks_viewer_id_fkey" FOREIGN KEY ("viewer_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "place_review_blocks" ADD CONSTRAINT "place_review_blocks_author_id_fkey" FOREIGN KEY ("author_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "groups" ADD CONSTRAINT "groups_owner_id_fkey" FOREIGN KEY ("owner_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "groups" ADD CONSTRAINT "groups_profile_media_id_fkey" FOREIGN KEY ("profile_media_id") REFERENCES "media_assets"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "groups" ADD CONSTRAINT "groups_id_owner_id_fkey" FOREIGN KEY ("id", "owner_id") REFERENCES "group_members"("group_id", "user_id") ON DELETE NO ACTION ON UPDATE NO ACTION DEFERRABLE INITIALLY DEFERRED;

-- AddForeignKey
ALTER TABLE "group_members" ADD CONSTRAINT "group_members_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "groups"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "group_members" ADD CONSTRAINT "group_members_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "group_invitations" ADD CONSTRAINT "group_invitations_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "groups"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "group_invitations" ADD CONSTRAINT "group_invitations_invited_by_user_id_fkey" FOREIGN KEY ("invited_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "group_invitations" ADD CONSTRAINT "group_invitations_invitee_user_id_fkey" FOREIGN KEY ("invitee_user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outings" ADD CONSTRAINT "outings_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "groups"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outings" ADD CONSTRAINT "outings_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outings" ADD CONSTRAINT "outings_selected_place_id_fkey" FOREIGN KEY ("selected_place_id") REFERENCES "places"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outings" ADD CONSTRAINT "outings_location_category_id_fkey" FOREIGN KEY ("location_category_id") REFERENCES "place_categories"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outings" ADD CONSTRAINT "outings_cover_media_id_fkey" FOREIGN KEY ("cover_media_id") REFERENCES "media_assets"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outings" ADD CONSTRAINT "outings_id_current_round_number_fkey" FOREIGN KEY ("id", "current_round_number") REFERENCES "outing_voting_rounds"("outing_id", "round_number") ON DELETE NO ACTION ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outings" ADD CONSTRAINT "outings_id_current_round_number_winning_option_id_fkey" FOREIGN KEY ("id", "current_round_number", "winning_option_id") REFERENCES "outing_voting_round_options"("outing_id", "round_number", "option_id") ON DELETE NO ACTION ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_participants" ADD CONSTRAINT "outing_participants_outing_id_fkey" FOREIGN KEY ("outing_id") REFERENCES "outings"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_participants" ADD CONSTRAINT "outing_participants_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_participants" ADD CONSTRAINT "outing_participants_invited_by_user_id_fkey" FOREIGN KEY ("invited_by_user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_attendance" ADD CONSTRAINT "outing_attendance_outing_id_user_id_fkey" FOREIGN KEY ("outing_id", "user_id") REFERENCES "outing_participants"("outing_id", "user_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_arrivals" ADD CONSTRAINT "outing_arrivals_outing_id_user_id_fkey" FOREIGN KEY ("outing_id", "user_id") REFERENCES "outing_participants"("outing_id", "user_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "saved_outings" ADD CONSTRAINT "saved_outings_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "saved_outings" ADD CONSTRAINT "saved_outings_outing_id_fkey" FOREIGN KEY ("outing_id") REFERENCES "outings"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_vote_options" ADD CONSTRAINT "outing_vote_options_outing_id_fkey" FOREIGN KEY ("outing_id") REFERENCES "outings"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_vote_options" ADD CONSTRAINT "outing_vote_options_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_vote_options" ADD CONSTRAINT "outing_vote_options_category_id_fkey" FOREIGN KEY ("category_id") REFERENCES "place_categories"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_vote_options" ADD CONSTRAINT "outing_vote_options_cover_media_id_fkey" FOREIGN KEY ("cover_media_id") REFERENCES "media_assets"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_voting_rounds" ADD CONSTRAINT "outing_voting_rounds_outing_id_fkey" FOREIGN KEY ("outing_id") REFERENCES "outings"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_voting_round_options" ADD CONSTRAINT "outing_voting_round_options_outing_id_round_number_fkey" FOREIGN KEY ("outing_id", "round_number") REFERENCES "outing_voting_rounds"("outing_id", "round_number") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_voting_round_options" ADD CONSTRAINT "outing_voting_round_options_option_id_outing_id_fkey" FOREIGN KEY ("option_id", "outing_id") REFERENCES "outing_vote_options"("id", "outing_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_votes" ADD CONSTRAINT "outing_votes_outing_id_user_id_fkey" FOREIGN KEY ("outing_id", "user_id") REFERENCES "outing_participants"("outing_id", "user_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_votes" ADD CONSTRAINT "outing_votes_outing_id_round_number_option_id_fkey" FOREIGN KEY ("outing_id", "round_number", "option_id") REFERENCES "outing_voting_round_options"("outing_id", "round_number", "option_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_drafts" ADD CONSTRAINT "outing_drafts_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_drafts" ADD CONSTRAINT "outing_drafts_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "groups"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_draft_guests" ADD CONSTRAINT "outing_draft_guests_draft_id_fkey" FOREIGN KEY ("draft_id") REFERENCES "outing_drafts"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_draft_guests" ADD CONSTRAINT "outing_draft_guests_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_draft_places" ADD CONSTRAINT "outing_draft_places_draft_id_fkey" FOREIGN KEY ("draft_id") REFERENCES "outing_drafts"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_draft_places" ADD CONSTRAINT "outing_draft_places_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "outing_draft_places" ADD CONSTRAINT "outing_draft_places_category_id_fkey" FOREIGN KEY ("category_id") REFERENCES "place_categories"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "saved_places" ADD CONSTRAINT "saved_places_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "saved_places" ADD CONSTRAINT "saved_places_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "saved_locations" ADD CONSTRAINT "saved_locations_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "saved_locations" ADD CONSTRAINT "saved_locations_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "default_starting_locations" ADD CONSTRAINT "default_starting_locations_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "default_starting_locations" ADD CONSTRAINT "default_starting_locations_user_id_saved_location_id_fkey" FOREIGN KEY ("user_id", "saved_location_id") REFERENCES "saved_locations"("user_id", "id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "default_starting_locations" ADD CONSTRAINT "default_starting_locations_user_id_saved_place_id_fkey" FOREIGN KEY ("user_id", "saved_place_id") REFERENCES "saved_places"("user_id", "place_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "starting_location_overrides" ADD CONSTRAINT "starting_location_overrides_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "starting_location_overrides" ADD CONSTRAINT "starting_location_overrides_meetup_session_id_fkey" FOREIGN KEY ("meetup_session_id") REFERENCES "meetup_sessions"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "starting_location_overrides" ADD CONSTRAINT "starting_location_overrides_outing_id_fkey" FOREIGN KEY ("outing_id") REFERENCES "outings"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "starting_location_overrides" ADD CONSTRAINT "starting_location_overrides_user_id_saved_location_id_fkey" FOREIGN KEY ("user_id", "saved_location_id") REFERENCES "saved_locations"("user_id", "id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "starting_location_overrides" ADD CONSTRAINT "starting_location_overrides_user_id_saved_place_id_fkey" FOREIGN KEY ("user_id", "saved_place_id") REFERENCES "saved_places"("user_id", "place_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "user_location_privacy" ADD CONSTRAINT "user_location_privacy_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "group_location_privacy_overrides" ADD CONSTRAINT "group_location_privacy_overrides_group_id_user_id_fkey" FOREIGN KEY ("group_id", "user_id") REFERENCES "group_members"("group_id", "user_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_sessions" ADD CONSTRAINT "meetup_sessions_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "groups"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_sessions" ADD CONSTRAINT "meetup_sessions_outing_id_fkey" FOREIGN KEY ("outing_id") REFERENCES "outings"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_sessions" ADD CONSTRAINT "meetup_sessions_created_by_user_id_fkey" FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_participants" ADD CONSTRAINT "meetup_participants_meetup_session_id_fkey" FOREIGN KEY ("meetup_session_id") REFERENCES "meetup_sessions"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_participants" ADD CONSTRAINT "meetup_participants_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_location_requests" ADD CONSTRAINT "meetup_location_requests_participant_id_fkey" FOREIGN KEY ("participant_id") REFERENCES "meetup_participants"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_location_requests" ADD CONSTRAINT "meetup_location_requests_requested_by_fkey" FOREIGN KEY ("requested_by") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_preferences" ADD CONSTRAINT "meetup_preferences_meetup_session_id_fkey" FOREIGN KEY ("meetup_session_id") REFERENCES "meetup_sessions"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_preferences" ADD CONSTRAINT "meetup_preferences_country_id_fkey" FOREIGN KEY ("country_id") REFERENCES "countries"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_preference_governorates" ADD CONSTRAINT "meetup_preference_governorates_meetup_session_id_fkey" FOREIGN KEY ("meetup_session_id") REFERENCES "meetup_preferences"("meetup_session_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_preference_governorates" ADD CONSTRAINT "meetup_preference_governorates_governorate_id_fkey" FOREIGN KEY ("governorate_id") REFERENCES "governorates"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_preference_categories" ADD CONSTRAINT "meetup_preference_categories_meetup_session_id_fkey" FOREIGN KEY ("meetup_session_id") REFERENCES "meetup_preferences"("meetup_session_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_preference_categories" ADD CONSTRAINT "meetup_preference_categories_category_id_fkey" FOREIGN KEY ("category_id") REFERENCES "place_categories"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_preference_budgets" ADD CONSTRAINT "meetup_preference_budgets_meetup_session_id_fkey" FOREIGN KEY ("meetup_session_id") REFERENCES "meetup_preferences"("meetup_session_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_calculations" ADD CONSTRAINT "meetup_calculations_meetup_session_id_fkey" FOREIGN KEY ("meetup_session_id") REFERENCES "meetup_sessions"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_calculation_participants" ADD CONSTRAINT "meetup_calculation_participants_calculation_id_fkey" FOREIGN KEY ("calculation_id") REFERENCES "meetup_calculations"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_calculation_participants" ADD CONSTRAINT "meetup_calculation_participants_participant_id_fkey" FOREIGN KEY ("participant_id") REFERENCES "meetup_participants"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_calculation_candidates" ADD CONSTRAINT "meetup_calculation_candidates_calculation_id_fkey" FOREIGN KEY ("calculation_id") REFERENCES "meetup_calculations"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_calculation_candidates" ADD CONSTRAINT "meetup_calculation_candidates_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_recommendations" ADD CONSTRAINT "meetup_recommendations_calculation_id_fkey" FOREIGN KEY ("calculation_id") REFERENCES "meetup_calculations"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_recommendations" ADD CONSTRAINT "meetup_recommendations_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_travel_estimates" ADD CONSTRAINT "meetup_travel_estimates_recommendation_id_fkey" FOREIGN KEY ("recommendation_id") REFERENCES "meetup_recommendations"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_travel_estimates" ADD CONSTRAINT "meetup_travel_estimates_participant_id_fkey" FOREIGN KEY ("participant_id") REFERENCES "meetup_participants"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_discovery_searches" ADD CONSTRAINT "meetup_discovery_searches_meetup_session_id_fkey" FOREIGN KEY ("meetup_session_id") REFERENCES "meetup_sessions"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_discovery_searches" ADD CONSTRAINT "meetup_discovery_searches_requester_id_fkey" FOREIGN KEY ("requester_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_discovery_batches" ADD CONSTRAINT "meetup_discovery_batches_search_id_fkey" FOREIGN KEY ("search_id") REFERENCES "meetup_discovery_searches"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_discovery_batches" ADD CONSTRAINT "meetup_discovery_batches_calculation_id_fkey" FOREIGN KEY ("calculation_id") REFERENCES "meetup_calculations"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_discovery_batches" ADD CONSTRAINT "meetup_discovery_batches_search_id_previous_batch_id_fkey" FOREIGN KEY ("search_id", "previous_batch_id") REFERENCES "meetup_discovery_batches"("search_id", "id") ON DELETE NO ACTION ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_discovery_results" ADD CONSTRAINT "meetup_discovery_results_search_id_fkey" FOREIGN KEY ("search_id") REFERENCES "meetup_discovery_searches"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_discovery_results" ADD CONSTRAINT "meetup_discovery_results_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_discovery_results" ADD CONSTRAINT "meetup_discovery_results_search_id_batch_id_fkey" FOREIGN KEY ("search_id", "batch_id") REFERENCES "meetup_discovery_batches"("search_id", "id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "meetup_discovery_results" ADD CONSTRAINT "meetup_discovery_results_recommendation_id_place_id_fkey" FOREIGN KEY ("recommendation_id", "place_id") REFERENCES "meetup_recommendations"("id", "place_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "chat_messages" ADD CONSTRAINT "chat_messages_outing_id_sender_id_fkey" FOREIGN KEY ("outing_id", "sender_id") REFERENCES "outing_participants"("outing_id", "user_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "chat_reads" ADD CONSTRAINT "chat_reads_outing_id_user_id_fkey" FOREIGN KEY ("outing_id", "user_id") REFERENCES "outing_participants"("outing_id", "user_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "chat_reads" ADD CONSTRAINT "chat_reads_outing_id_last_read_message_id_fkey" FOREIGN KEY ("outing_id", "last_read_message_id") REFERENCES "chat_messages"("outing_id", "id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "groups"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_outing_id_fkey" FOREIGN KEY ("outing_id") REFERENCES "outings"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "notification_events" ADD CONSTRAINT "notification_events_recipient_user_id_fkey" FOREIGN KEY ("recipient_user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "notification_events" ADD CONSTRAINT "notification_events_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "groups"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "notification_events" ADD CONSTRAINT "notification_events_outing_id_fkey" FOREIGN KEY ("outing_id") REFERENCES "outings"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "notification_events" ADD CONSTRAINT "notification_events_group_invitation_id_fkey" FOREIGN KEY ("group_invitation_id") REFERENCES "group_invitations"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "notification_delivery_logs" ADD CONSTRAINT "notification_delivery_logs_event_id_fkey" FOREIGN KEY ("event_id") REFERENCES "notification_events"("id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "departure_reminders" ADD CONSTRAINT "departure_reminders_notification_event_id_fkey" FOREIGN KEY ("notification_event_id") REFERENCES "notification_events"("id") ON DELETE SET NULL ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "departure_reminders" ADD CONSTRAINT "departure_reminders_outing_id_user_id_fkey" FOREIGN KEY ("outing_id", "user_id") REFERENCES "outing_participants"("outing_id", "user_id") ON DELETE CASCADE ON UPDATE NO ACTION;

-- AddForeignKey
ALTER TABLE "account_deletion_media" ADD CONSTRAINT "account_deletion_media_account_key_fkey" FOREIGN KEY ("account_key") REFERENCES "account_deletions"("account_key") ON DELETE CASCADE ON UPDATE NO ACTION;

ALTER TABLE user_notification_preferences
  ADD CONSTRAINT ck_user_notification_preferences_preparation_minutes_range CHECK (preparation_minutes >= 0),
  ADD CONSTRAINT ck_user_notification_preferences_whatsapp_consent CHECK (NOT whatsapp_enabled OR (whatsapp_consent_at IS NOT NULL AND NULLIF(btrim(whatsapp_policy_version),'') IS NOT NULL));

ALTER TABLE password_recovery_limits
  ADD CONSTRAINT ck_password_recovery_limits_attempts_range CHECK (attempts >= 0);

ALTER TABLE countries
  ADD CONSTRAINT ck_countries_default_currency_format CHECK (default_currency ~ '^[A-Z]{3}$'),
  ADD CONSTRAINT ck_countries_center_latitude_range CHECK (center_latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_countries_center_longitude_range CHECK (center_longitude BETWEEN -180 AND 180),
  ADD CONSTRAINT ck_countries_iso CHECK (iso2 ~ '^[A-Z]{2}$' AND iso3 ~ '^[A-Z]{3}$'),
  ADD CONSTRAINT ck_countries_defaults_supported CHECK (default_language = ANY(supported_languages) AND default_timezone = ANY(supported_timezones) AND array_position(supported_languages,NULL) IS NULL AND array_position(supported_timezones,NULL) IS NULL),
  ADD CONSTRAINT ck_countries_zoom CHECK (default_zoom >= 0 AND default_zoom <= 24);

ALTER TABLE governorates
  ADD CONSTRAINT ck_governorates_center_latitude_range CHECK (center_latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_governorates_center_latitude_pair CHECK ((center_latitude IS NULL) = (center_longitude IS NULL)),
  ADD CONSTRAINT ck_governorates_center_longitude_range CHECK (center_longitude BETWEEN -180 AND 180);

ALTER TABLE areas
  ADD CONSTRAINT ck_areas_center_latitude_range CHECK (center_latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_areas_center_latitude_pair CHECK ((center_latitude IS NULL) = (center_longitude IS NULL)),
  ADD CONSTRAINT ck_areas_center_longitude_range CHECK (center_longitude BETWEEN -180 AND 180),
  ADD CONSTRAINT ck_areas_confidence_range CHECK (confidence BETWEEN 0 AND 1);

ALTER TABLE place_vibes
  ADD CONSTRAINT ck_place_vibes_confidence_range CHECK (confidence BETWEEN 0 AND 1);

ALTER TABLE places
  ADD CONSTRAINT ck_places_latitude_range CHECK (latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_places_longitude_range CHECK (longitude BETWEEN -180 AND 180),
  ADD CONSTRAINT ck_places_geography_confidence_range CHECK (geography_confidence BETWEEN 0 AND 1);

ALTER TABLE place_sources
  ADD CONSTRAINT ck_place_sources_match_confidence_range CHECK (match_confidence BETWEEN 0 AND 1),
  ADD CONSTRAINT ck_place_sources_missing_count_range CHECK (missing_count >= 0),
  ADD CONSTRAINT ck_place_sources_time_order CHECK (last_seen_at >= first_seen_at);

ALTER TABLE place_import_candidates
  ADD CONSTRAINT ck_place_import_candidates_match_confidence_range CHECK (match_confidence BETWEEN 0 AND 1);

ALTER TABLE place_sync_runs
  ADD CONSTRAINT ck_place_sync_runs_processed_count_range CHECK (processed_count >= 0),
  ADD CONSTRAINT ck_place_sync_runs_imported_count_range CHECK (imported_count >= 0),
  ADD CONSTRAINT ck_place_sync_runs_updated_count_range CHECK (updated_count >= 0),
  ADD CONSTRAINT ck_place_sync_runs_skipped_count_range CHECK (skipped_count >= 0),
  ADD CONSTRAINT ck_place_sync_runs_closed_count_range CHECK (closed_count >= 0),
  ADD CONSTRAINT ck_place_sync_runs_failed_count_range CHECK (failed_count >= 0),
  ADD CONSTRAINT ck_place_sync_runs_time_order CHECK (completed_at >= started_at);

ALTER TABLE place_sync_regions
  ADD CONSTRAINT ck_place_sync_regions_processed_count_range CHECK (processed_count >= 0);

ALTER TABLE place_eligibility_policies
  ADD CONSTRAINT ck_place_eligibility_policies_version_positive CHECK (version > 0);

ALTER TABLE place_suppressions
  ADD CONSTRAINT ck_place_suppressions_policy_version_positive CHECK (policy_version > 0);

ALTER TABLE place_eligibility_history
  ADD CONSTRAINT ck_place_eligibility_history_policy_version_positive CHECK (policy_version > 0);

ALTER TABLE media_assets
  ADD CONSTRAINT ck_media_assets_file_size_range CHECK (file_size >= 0),
  ADD CONSTRAINT ck_media_assets_width_positive CHECK (width > 0),
  ADD CONSTRAINT ck_media_assets_height_positive CHECK (height > 0);

ALTER TABLE place_budgets
  ADD CONSTRAINT ck_place_budgets_min_per_person_range CHECK (min_per_person >= 0 AND min_per_person < 'Infinity'),
  ADD CONSTRAINT ck_place_budgets_max_per_person_range CHECK (max_per_person >= 0 AND max_per_person < 'Infinity'),
  ADD CONSTRAINT ck_place_budgets_currency_format CHECK (currency ~ '^[A-Z]{3}$'),
  ADD CONSTRAINT ck_place_budgets_price_order CHECK (min_per_person <= max_per_person);

ALTER TABLE place_prices
  ADD CONSTRAINT ck_place_prices_amount_range CHECK (amount >= 0 AND amount < 'Infinity'),
  ADD CONSTRAINT ck_place_prices_currency_format CHECK (currency ~ '^[A-Z]{3}$');

ALTER TABLE place_rating_statistics
  ADD CONSTRAINT ck_place_rating_statistics_rating_sum_range CHECK (rating_sum >= 0),
  ADD CONSTRAINT ck_place_rating_statistics_rating_count_range CHECK (rating_count >= 0),
  ADD CONSTRAINT ck_place_rating_statistics_written_review_count_range CHECK (written_review_count >= 0),
  ADD CONSTRAINT ck_place_rating_statistics_one_star_count_range CHECK (one_star_count >= 0),
  ADD CONSTRAINT ck_place_rating_statistics_two_star_count_range CHECK (two_star_count >= 0),
  ADD CONSTRAINT ck_place_rating_statistics_three_star_count_range CHECK (three_star_count >= 0),
  ADD CONSTRAINT ck_place_rating_statistics_four_star_count_range CHECK (four_star_count >= 0),
  ADD CONSTRAINT ck_place_rating_statistics_five_star_count_range CHECK (five_star_count >= 0),
  ADD CONSTRAINT ck_place_rating_statistics_histogram CHECK (rating_count::bigint = one_star_count::bigint + two_star_count + three_star_count + four_star_count + five_star_count AND rating_sum = one_star_count::bigint + 2::bigint*two_star_count + 3::bigint*three_star_count + 4::bigint*four_star_count + 5::bigint*five_star_count AND written_review_count <= rating_count);

ALTER TABLE place_external_ratings
  ADD CONSTRAINT ck_place_external_ratings_rating_scale_positive CHECK (rating_scale > 0),
  ADD CONSTRAINT ck_place_external_ratings_rating_count_range CHECK (rating_count >= 0),
  ADD CONSTRAINT ck_place_external_ratings_rating_range CHECK (average_rating BETWEEN 0 AND rating_scale);

ALTER TABLE outings
  ADD CONSTRAINT ck_outings_location_latitude_range CHECK (location_latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_outings_location_latitude_pair CHECK ((location_latitude IS NULL) = (location_longitude IS NULL)),
  ADD CONSTRAINT ck_outings_location_longitude_range CHECK (location_longitude BETWEEN -180 AND 180),
  ADD CONSTRAINT ck_outings_current_round_number_positive CHECK (current_round_number > 0),
  ADD CONSTRAINT ck_outings_travel_input_version_positive CHECK (travel_input_version > 0),
  ADD CONSTRAINT ck_outings_schedule_order CHECK (ends_at IS NULL OR (scheduled_at IS NOT NULL AND ends_at > scheduled_at)),
  ADD CONSTRAINT ck_outings_winning_round CHECK (winning_option_id IS NULL OR current_round_number IS NOT NULL),
  ADD CONSTRAINT ck_outings_scope CHECK (outing_type <> 'group' OR group_id IS NOT NULL),
  ADD CONSTRAINT ck_outings_confirmed_destination CHECK (status <> 'confirmed' OR (scheduled_at IS NOT NULL AND location_name IS NOT NULL AND (selected_place_id IS NOT NULL OR location_latitude IS NOT NULL)));

ALTER TABLE outing_arrivals
  ADD CONSTRAINT ck_outing_arrivals_verification_distance_range CHECK (verification_distance >= 0 AND verification_distance < 'Infinity'),
  ADD CONSTRAINT ck_outing_arrivals_location_accuracy_range CHECK (location_accuracy >= 0 AND location_accuracy < 'Infinity');

ALTER TABLE outing_vote_options
  ADD CONSTRAINT ck_outing_vote_options_latitude_range CHECK (latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_outing_vote_options_latitude_pair CHECK ((latitude IS NULL) = (longitude IS NULL)),
  ADD CONSTRAINT ck_outing_vote_options_longitude_range CHECK (longitude BETWEEN -180 AND 180);

ALTER TABLE outing_voting_rounds
  ADD CONSTRAINT ck_outing_voting_rounds_round_number_positive CHECK (round_number > 0),
  ADD CONSTRAINT ck_outing_voting_rounds_time_order CHECK (ends_at > starts_at AND (closed_at IS NULL OR closed_at >= starts_at)),
  ADD CONSTRAINT ck_outing_voting_rounds_active CHECK ((status = 'active') = (closed_at IS NULL));

ALTER TABLE outing_voting_round_options
  ADD CONSTRAINT ck_outing_voting_round_options_round_number_positive CHECK (round_number > 0);

ALTER TABLE outing_votes
  ADD CONSTRAINT ck_outing_votes_round_number_positive CHECK (round_number > 0);

ALTER TABLE outing_draft_places
  ADD CONSTRAINT ck_outing_draft_places_latitude_range CHECK (latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_outing_draft_places_latitude_pair CHECK ((latitude IS NULL) = (longitude IS NULL)),
  ADD CONSTRAINT ck_outing_draft_places_longitude_range CHECK (longitude BETWEEN -180 AND 180);

ALTER TABLE saved_locations
  ADD CONSTRAINT ck_saved_locations_latitude_range CHECK (latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_saved_locations_longitude_range CHECK (longitude BETWEEN -180 AND 180);

ALTER TABLE starting_location_overrides
  ADD CONSTRAINT ck_starting_location_overrides_latitude_range CHECK (latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_starting_location_overrides_latitude_pair CHECK ((latitude IS NULL) = (longitude IS NULL)),
  ADD CONSTRAINT ck_starting_location_overrides_longitude_range CHECK (longitude BETWEEN -180 AND 180);

ALTER TABLE group_location_privacy_overrides
  ADD CONSTRAINT ck_group_location_privacy_overrides_policy_version_nonempty CHECK (btrim(policy_version) <> ''),
  ADD CONSTRAINT ck_group_location_privacy_overrides_routing_consent CHECK (routing_usage_override IS DISTINCT FROM TRUE OR (consent_at IS NOT NULL AND NULLIF(btrim(policy_version),'') IS NOT NULL));

ALTER TABLE meetup_sessions
  ADD CONSTRAINT ck_meetup_sessions_input_version_positive CHECK (input_version > 0);

ALTER TABLE meetup_participants
  ADD CONSTRAINT ck_meetup_participants_manual_latitude_range CHECK (manual_latitude BETWEEN -90 AND 90),
  ADD CONSTRAINT ck_meetup_participants_manual_latitude_pair CHECK ((manual_latitude IS NULL) = (manual_longitude IS NULL)),
  ADD CONSTRAINT ck_meetup_participants_manual_longitude_range CHECK (manual_longitude BETWEEN -180 AND 180);

ALTER TABLE meetup_calculations
  ADD CONSTRAINT ck_meetup_calculations_input_version_positive CHECK (input_version > 0),
  ADD CONSTRAINT ck_meetup_calculations_attempt_positive CHECK (attempt > 0),
  ADD CONSTRAINT ck_meetup_calculations_intended_participant_count_range CHECK (intended_participant_count >= 0),
  ADD CONSTRAINT ck_meetup_calculations_included_participant_count_range CHECK (included_participant_count >= 0),
  ADD CONSTRAINT ck_meetup_calculations_unavailable_participant_count_range CHECK (unavailable_participant_count >= 0),
  ADD CONSTRAINT ck_meetup_calculations_candidate_count_range CHECK (candidate_count >= 0),
  ADD CONSTRAINT ck_meetup_calculations_expansion_iterations_range CHECK (expansion_iterations >= 0),
  ADD CONSTRAINT ck_meetup_calculations_participant_counts CHECK (included_participant_count + unavailable_participant_count <= intended_participant_count),
  ADD CONSTRAINT ck_meetup_calculations_time_order CHECK (completed_at >= started_at);

ALTER TABLE meetup_recommendations
  ADD CONSTRAINT ck_meetup_recommendations_rank_positive CHECK (rank > 0),
  ADD CONSTRAINT ck_meetup_recommendations_average_duration_seconds_range CHECK (average_duration_seconds >= 0 AND average_duration_seconds < 'Infinity'),
  ADD CONSTRAINT ck_meetup_recommendations_minimum_duration_seconds_range CHECK (minimum_duration_seconds >= 0),
  ADD CONSTRAINT ck_meetup_recommendations_maximum_duration_seconds_range CHECK (maximum_duration_seconds >= 0),
  ADD CONSTRAINT ck_meetup_recommendations_total_duration_seconds_range CHECK (total_duration_seconds >= 0),
  ADD CONSTRAINT ck_meetup_recommendations_total_distance_meters_range CHECK (total_distance_meters >= 0 AND total_distance_meters < 'Infinity'),
  ADD CONSTRAINT ck_meetup_recommendations_duration_spread_seconds_range CHECK (duration_spread_seconds >= 0),
  ADD CONSTRAINT ck_meetup_recommendations_duration_order CHECK (minimum_duration_seconds <= average_duration_seconds AND average_duration_seconds <= maximum_duration_seconds AND duration_spread_seconds = maximum_duration_seconds - minimum_duration_seconds),
  ADD CONSTRAINT ck_meetup_recommendations_rating_range CHECK (bayesian_rating BETWEEN 0 AND 5);

ALTER TABLE meetup_travel_estimates
  ADD CONSTRAINT ck_meetup_travel_estimates_duration_seconds_range CHECK (duration_seconds >= 0),
  ADD CONSTRAINT ck_meetup_travel_estimates_distance_meters_range CHECK (distance_meters >= 0 AND distance_meters < 'Infinity');

ALTER TABLE meetup_discovery_searches
  ADD CONSTRAINT ck_meetup_discovery_searches_input_version_positive CHECK (input_version > 0);

ALTER TABLE meetup_discovery_batches
  ADD CONSTRAINT ck_meetup_discovery_batches_sequence_positive CHECK (sequence > 0),
  ADD CONSTRAINT ck_meetup_discovery_batches_candidate_count_range CHECK (candidate_count >= 0),
  ADD CONSTRAINT ck_meetup_discovery_batches_routed_count_range CHECK (routed_count >= 0);

ALTER TABLE notification_events
  ADD CONSTRAINT ck_notification_events_attempts_range CHECK (attempts >= 0),
  ADD CONSTRAINT ck_notification_events_max_attempts_positive CHECK (max_attempts > 0),
  ADD CONSTRAINT ck_notification_events_phone_e164 CHECK (recipient_phone ~ '^\+[1-9][0-9]{1,14}$'),
  ADD CONSTRAINT ck_notification_events_bounded_attempts CHECK (attempts <= max_attempts),
  ADD CONSTRAINT ck_notification_events_known_event CHECK (event_type IN ('group_created','member_joined','member_left','membership_activated','outing_created','outing_reminder','voting_started','voting_deadline_approaching','voting_closed','rsvp_opened','venue_reminder','arrival_reminder','arrival_changed','chat_updated','chat_deleted','conversation_read','invitation_resolved','group_invite','outing_invite','outing_updated','attendance_changed','chat_message','voting_closed_early','voting_deadline_reached','winner_selected','tie_break_selected','outing_confirmed','outing_cancelled','smart_meetup_changed','meetup_location_requested','departure_reminder','system'));

ALTER TABLE departure_reminders
  ADD CONSTRAINT ck_departure_reminders_duration_seconds_range CHECK (duration_seconds >= 0),
  ADD CONSTRAINT ck_departure_reminders_preparation_minutes_range CHECK (preparation_minutes >= 0),
  ADD CONSTRAINT ck_departure_reminders_travel_input_version_positive CHECK (travel_input_version > 0);

ALTER TABLE account_deletions
  ADD CONSTRAINT ck_account_deletions_attempts_range CHECK (attempts >= 0);

ALTER TABLE account_deletion_media
  ADD CONSTRAINT ck_account_deletion_media_attempts_range CHECK (attempts >= 0);

ALTER TABLE catalog_state
  ADD CONSTRAINT ck_catalog_state_revision_range CHECK (revision >= 0);

ALTER TABLE catalog_changes
  ADD CONSTRAINT ck_catalog_changes_revision_range CHECK (revision >= 0),
  ADD CONSTRAINT ck_catalog_changes_positive_revision CHECK (revision > 0);

ALTER TABLE users
  ADD CONSTRAINT ck_users_bcrypt_format CHECK (password_hash ~ '^\$2[aby]\$(0[4-9]|[12][0-9]|3[01])\$[./A-Za-z0-9]{53}$'),
  ADD CONSTRAINT ck_users_phone_e164 CHECK (phone ~ '^\+[1-9][0-9]{1,14}$');

ALTER TABLE password_recoveries
  ADD CONSTRAINT ck_recovery_digest_format CHECK (request_hash ~ '^[a-f0-9]{64}$'
    AND password_version ~ '^[a-f0-9]{64}$' AND (proof_hash IS NULL OR proof_hash ~ '^[a-f0-9]{64}$')
    AND (reset_hash IS NULL OR reset_hash ~ '^[a-f0-9]{64}$'));

ALTER TABLE password_recovery_limits
  ADD CONSTRAINT ck_recovery_limit_digest_format CHECK (key ~ '^[a-f0-9]{64}$');

ALTER TABLE group_invitations
  ADD CONSTRAINT ck_group_invitations_phone_e164 CHECK (invited_phone ~ '^\+[1-9][0-9]{1,14}$'),
  ADD CONSTRAINT ck_group_invitations_time_order CHECK (expires_at > created_at AND (resolved_at IS NULL OR resolved_at >= created_at));

ALTER TABLE place_reviews
  ADD CONSTRAINT ck_place_reviews_rating_range CHECK (rating BETWEEN 1 AND 5);

ALTER TABLE place_review_blocks
  ADD CONSTRAINT ck_place_review_blocks_different_users CHECK (viewer_id <> author_id);

ALTER TABLE place_opening_intervals
  ADD CONSTRAINT ck_place_opening_intervals_hours_order CHECK ((closes_next_day AND closes_at <= opens_at) OR (NOT closes_next_day AND closes_at > opens_at));

ALTER TABLE place_exception_intervals
  ADD CONSTRAINT ck_place_exception_intervals_hours_order CHECK ((closes_next_day AND closes_at <= opens_at) OR (NOT closes_next_day AND closes_at > opens_at));

ALTER TABLE outing_drafts
  ADD CONSTRAINT ck_outing_drafts_schedule_order CHECK (ends_at IS NULL OR (scheduled_at IS NOT NULL AND ends_at > scheduled_at));

ALTER TABLE meetup_preferences
  ADD CONSTRAINT ck_meetup_preferences_rating_range CHECK (minimum_rating BETWEEN 1 AND 5);

ALTER TABLE meetup_discovery_results
  ADD CONSTRAINT ck_meetup_discovery_results_position_bound CHECK (position BETWEEN 1 AND 50);

ALTER TABLE notifications
  ADD CONSTRAINT ck_notifications_known_type CHECK (type IN ('outing','group','chat','vote','invitation','system','smart_meetup','departure_reminder'));

ALTER TABLE user_location_privacy
  ADD CONSTRAINT ck_user_location_privacy_routing_consent CHECK (NOT automatic_routing_usage OR (consent_at IS NOT NULL AND NULLIF(btrim(consent_policy_version),'') IS NOT NULL));


-- Direct SQL and ORM writers share the same database clock for updates.
CREATE FUNCTION v2_stamp_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := clock_timestamp();
  RETURN NEW;
END;
$$;
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON user_notification_preferences
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON user_fcm_tokens
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON countries
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON governorates
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON areas
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON category_groups
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_categories
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON vibes
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON brands
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON brand_sources
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON brand_markets
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON places
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON data_sources
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_sources
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_import_candidates
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_suppressions
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON media_assets
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON media_provenance
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_images
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON brand_assets
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_budgets
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_prices
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_opening_days
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_opening_exceptions
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_reviews
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_rating_statistics
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON place_review_reports
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON groups
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON group_invitations
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON outings
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON outing_participants
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON outing_attendance
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON outing_voting_rounds
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON outing_votes
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON outing_drafts
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON saved_locations
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON default_starting_locations
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON starting_location_overrides
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON user_location_privacy
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON group_location_privacy_overrides
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON meetup_sessions
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON meetup_participants
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON meetup_location_requests
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON meetup_preferences
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON meetup_calculations
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON meetup_discovery_searches
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON meetup_discovery_batches
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON chat_messages
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON notification_events
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON departure_reminders
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();
CREATE TRIGGER stamp_updated_at BEFORE UPDATE ON catalog_state
  FOR EACH ROW EXECUTE FUNCTION v2_stamp_updated_at();

CREATE FUNCTION v2_initialize_user() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO user_notification_preferences (user_id) VALUES (NEW.id);
  INSERT INTO user_location_privacy (user_id) VALUES (NEW.id);
  RETURN NULL;
END;
$$;

CREATE TRIGGER initialize_user AFTER INSERT ON users
  FOR EACH ROW EXECUTE FUNCTION v2_initialize_user();

-- Prefer the creator's active country, then the seeded Egypt market.
CREATE FUNCTION v2_initialize_meetup_preferences() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  default_country uuid;
BEGIN
  SELECT c.id INTO default_country
    FROM countries c JOIN users u ON u.id = NEW.created_by_user_id
    WHERE c.is_active AND (c.id = u.default_country_id OR c.iso2 = 'EG')
    ORDER BY (c.id = u.default_country_id) DESC NULLS LAST LIMIT 1;
  IF default_country IS NULL THEN
    RAISE EXCEPTION 'An active country must be seeded before opening a meetup session';
  END IF;
  INSERT INTO meetup_preferences (meetup_session_id, country_id) VALUES (NEW.id, default_country);
  RETURN NULL;
END;
$$;

CREATE TRIGGER initialize_meetup AFTER INSERT ON meetup_sessions
  FOR EACH ROW EXECUTE FUNCTION v2_initialize_meetup_preferences();

-- Keep consumed OTP replay markers for a day after grant expiry, as in the
-- original recovery flow. Each cleanup uses an indexed, bounded batch.
CREATE FUNCTION v2_purge_expired_auth() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  DELETE FROM password_recoveries WHERE request_hash IN (
    SELECT request_hash FROM password_recoveries
    WHERE expires_at < statement_timestamp() - interval '1 day'
    ORDER BY expires_at LIMIT 100 FOR UPDATE SKIP LOCKED
  );
  DELETE FROM password_recovery_limits WHERE key IN (
    SELECT key FROM password_recovery_limits WHERE expires_at < statement_timestamp()
    ORDER BY expires_at LIMIT 100 FOR UPDATE SKIP LOCKED
  );
  RETURN NULL;
END;
$$;

CREATE TRIGGER purge_expired_recoveries AFTER INSERT ON password_recoveries
  FOR EACH STATEMENT EXECUTE FUNCTION v2_purge_expired_auth();
CREATE TRIGGER purge_expired_limits AFTER INSERT ON password_recovery_limits
  FOR EACH STATEMENT EXECUTE FUNCTION v2_purge_expired_auth();

-- Called by the database maintenance job after invalidation has committed.
CREATE FUNCTION v2_purge_invalid_fcm_tokens() RETURNS bigint LANGUAGE sql AS $$
  WITH removed AS (
    DELETE FROM user_fcm_tokens WHERE id IN (
      SELECT id FROM user_fcm_tokens WHERE invalidated_at IS NOT NULL
      ORDER BY invalidated_at LIMIT 500 FOR UPDATE SKIP LOCKED
    ) RETURNING 1
  ) SELECT count(*) FROM removed;
$$;
REVOKE ALL ON FUNCTION v2_purge_invalid_fcm_tokens() FROM PUBLIC;

-- Cross-row constraints. Ordinary keys, indexes and scalar ranges are in the core baseline.
CREATE UNIQUE INDEX eligibility_one_active ON place_eligibility_policies(country_id) WHERE is_active;
CREATE UNIQUE INDEX suppression_active_place ON place_suppressions(country_id, place_id) WHERE is_active AND place_id IS NOT NULL;
CREATE UNIQUE INDEX suppression_active_source ON place_suppressions(country_id, source_id, object_type, external_id) WHERE is_active AND source_id IS NOT NULL;
CREATE UNIQUE INDEX suppression_active_fingerprint ON place_suppressions(country_id, physical_fingerprint) WHERE is_active AND physical_fingerprint IS NOT NULL;
CREATE UNIQUE INDEX place_one_published_cover ON place_images(place_id) WHERE image_role='cover' AND publication_status='published';
CREATE UNIQUE INDEX brand_one_active_asset ON brand_assets(brand_id, country_id, locale, asset_type) NULLS NOT DISTINCT WHERE is_active;
CREATE UNIQUE INDEX group_one_pending_invitation ON group_invitations(group_id, invited_phone) WHERE status='pending';
CREATE UNIQUE INDEX outing_one_active_round ON outing_voting_rounds(outing_id) WHERE status='active';
CREATE UNIQUE INDEX outing_manual_vote_option ON outing_vote_options(outing_id, lower(btrim(snapshot_name)), latitude, longitude, lower(btrim(snapshot_address))) NULLS NOT DISTINCT WHERE place_id IS NULL;
CREATE UNIQUE INDEX override_one_session ON starting_location_overrides(user_id, meetup_session_id) WHERE meetup_session_id IS NOT NULL;
CREATE UNIQUE INDEX override_one_outing ON starting_location_overrides(user_id, outing_id) WHERE outing_id IS NOT NULL;
CREATE UNIQUE INDEX discovery_running_batch ON meetup_discovery_batches(search_id) WHERE status='running';
CREATE UNIQUE INDEX session_active_group ON meetup_sessions(group_id) WHERE status='active' AND group_id IS NOT NULL AND outing_id IS NULL;
CREATE UNIQUE INDEX session_active_outing ON meetup_sessions(outing_id) WHERE status='active' AND outing_id IS NOT NULL;
CREATE UNIQUE INDEX session_active_standalone ON meetup_sessions(created_by_user_id) WHERE status='active' AND group_id IS NULL AND outing_id IS NULL;

ALTER TABLE place_suppressions ADD CONSTRAINT suppression_identity CHECK (
  num_nonnulls(source_id, object_type, external_id) IN (0,3)
  AND num_nonnulls(place_id, source_id, physical_fingerprint) > 0);
ALTER TABLE media_assets ADD CONSTRAINT media_storage_locator CHECK (
 (storage_type='r2' AND bucket<>'' AND object_key<>'' AND bucket IS NOT NULL AND object_key IS NOT NULL AND external_url IS NULL)
 OR (storage_type='external' AND external_url IS NOT NULL AND external_url ~ '^https?://' AND bucket IS NULL AND object_key IS NULL));
ALTER TABLE place_images ADD CONSTRAINT published_image_verified CHECK (publication_status<>'published' OR identity_status='verified');
ALTER TABLE places ADD CONSTRAINT published_place_eligible CHECK (publication_status<>'published' OR (eligibility_status='eligible' AND operational_status<>'permanently_closed'));
ALTER TABLE default_starting_locations ADD CONSTRAINT default_source_exclusive CHECK (num_nonnulls(saved_place_id, saved_location_id)=1);
ALTER TABLE starting_location_overrides ADD CONSTRAINT single_override_scope CHECK (num_nonnulls(meetup_session_id, outing_id)=1),
 ADD CONSTRAINT override_source_shape CHECK (
 CASE source_type WHEN 'manual_point' THEN latitude IS NOT NULL AND longitude IS NOT NULL AND num_nonnulls(saved_location_id,saved_place_id)=0
 WHEN 'default_location' THEN num_nonnulls(saved_location_id,saved_place_id,latitude,longitude)=0
 WHEN 'personal_location' THEN saved_location_id IS NOT NULL AND num_nonnulls(saved_place_id,latitude,longitude)=0
 WHEN 'saved_place' THEN saved_place_id IS NOT NULL AND num_nonnulls(saved_location_id,latitude,longitude)=0 ELSE false END);
ALTER TABLE user_notification_preferences ADD CONSTRAINT whatsapp_consent_evidence CHECK (NOT whatsapp_enabled OR (whatsapp_consent_at IS NOT NULL AND nullif(btrim(whatsapp_policy_version),'') IS NOT NULL));
ALTER TABLE meetup_sessions ADD CONSTRAINT valid_session_scope CHECK ((session_type='group')=(group_id IS NOT NULL));
ALTER TABLE meetup_participants ADD CONSTRAINT participant_location_shape CHECK (
 (participant_type='registered_user' AND user_id IS NOT NULL AND manual_latitude IS NULL AND manual_longitude IS NULL)
 OR (participant_type='manual' AND user_id IS NULL AND (manual_latitude IS NULL OR location_expires_at IS NOT NULL)
 AND (location_status<>'available' OR manual_latitude IS NOT NULL)));
ALTER TABLE meetup_travel_estimates ADD CONSTRAINT travel_estimate_available CHECK (
 (route_status='available' AND num_nonnulls(duration_seconds,distance_meters)=2) OR (route_status<>'available' AND num_nonnulls(duration_seconds,distance_meters)=0));
-- A unique (search_id, position) key and 50 possible positions give a hard concurrency-safe limit.
ALTER TABLE meetup_discovery_batches ADD CONSTRAINT batch_lease_pair CHECK (num_nonnulls(lease_token, lease_expires_at) IN (0,2));
ALTER TABLE notification_events ADD CONSTRAINT outbox_lease_state CHECK (
 (status='processing' AND lease_token IS NOT NULL AND lease_expires_at IS NOT NULL)
 OR (status<>'processing' AND lease_token IS NULL AND lease_expires_at IS NULL)),
 ADD CONSTRAINT outbox_attempts CHECK (attempts BETWEEN 0 AND max_attempts AND max_attempts>0);

-- Reject changes to scope anchors used by foreign-key-like trigger checks. Reparent by creating
-- the new scoped entity, allowing existing immutable snapshots to retain their original meaning.
CREATE FUNCTION v2_immutable_columns() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE col text;
BEGIN
 FOREACH col IN ARRAY TG_ARGV LOOP
   IF (to_jsonb(OLD)->col) IS DISTINCT FROM (to_jsonb(NEW)->col) THEN
     RAISE EXCEPTION 'Cannot reassign %.%',TG_TABLE_NAME,col USING ERRCODE='23514';
   END IF;
 END LOOP;
 RETURN NEW;
END $$;
CREATE TRIGGER territory_country_locked BEFORE UPDATE OF country_id ON governorates FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('country_id');
CREATE TRIGGER territory_governorate_locked BEFORE UPDATE OF governorate_id ON areas FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('governorate_id');
CREATE TRIGGER run_country_locked BEFORE UPDATE OF country_id,source_id ON place_sync_runs FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('country_id','source_id');
CREATE TRIGGER session_scope_locked BEFORE UPDATE OF group_id,outing_id,session_type,created_by_user_id ON meetup_sessions FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('group_id','outing_id','session_type','created_by_user_id');
CREATE TRIGGER participant_scope_locked BEFORE UPDATE OF meetup_session_id,user_id,participant_type ON meetup_participants FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('meetup_session_id','user_id','participant_type');
CREATE TRIGGER calculation_scope_locked BEFORE UPDATE OF meetup_session_id,input_version ON meetup_calculations FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('meetup_session_id','input_version');
CREATE TRIGGER recommendation_scope_locked BEFORE UPDATE OF calculation_id,place_id ON meetup_recommendations FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('calculation_id','place_id');
CREATE TRIGGER search_inputs_locked BEFORE UPDATE ON meetup_discovery_searches FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('meetup_session_id','requester_id','input_version','configuration_fingerprint','configuration_snapshot','random_seed','request_key');
CREATE TRIGGER batch_search_locked BEFORE UPDATE OF search_id,sequence ON meetup_discovery_batches FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('search_id','sequence');

CREATE VIEW discoverable_places AS
 SELECT p.* FROM places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
 JOIN countries c ON c.id=g.country_id JOIN place_categories k ON k.id=p.category_id JOIN category_groups cg ON cg.id=k.category_group_id
 WHERE p.publication_status='published' AND p.eligibility_status='eligible' AND p.operational_status<>'permanently_closed'
 AND a.status='verified' AND g.status='verified' AND c.is_active AND k.is_active AND cg.is_active
 AND NOT EXISTS (SELECT 1 FROM place_suppressions x WHERE x.country_id=c.id AND x.is_active
   AND (x.place_id=p.id OR EXISTS (SELECT 1 FROM place_sources ps WHERE ps.place_id=p.id
    AND (ps.source_id,ps.object_type,ps.external_id)=(x.source_id,x.object_type,x.external_id))));

CREATE FUNCTION v2_check_place() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE territory uuid; area_ok boolean; point geometry; governor_ok boolean; country_ok boolean;
BEGIN
 point:=ST_SetSRID(ST_MakePoint(NEW.longitude,NEW.latitude),4326);
 SELECT g.country_id,a.status='verified',g.status='verified',c.is_active INTO STRICT territory,area_ok,governor_ok,country_ok
 FROM areas a JOIN governorates g ON g.id=a.governorate_id JOIN countries c ON c.id=g.country_id
 WHERE a.id=NEW.area_id AND (a.boundary IS NULL OR ST_Covers(a.boundary,point))
 AND (g.boundary IS NULL OR ST_Covers(g.boundary,point)) AND (c.boundary IS NULL OR ST_Covers(c.boundary,point)) FOR SHARE OF a,g,c;
 IF NEW.brand_id IS NOT NULL THEN
   PERFORM 1 FROM brand_markets WHERE brand_id=NEW.brand_id AND country_id=territory FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'Brand has no market in this country' USING ERRCODE='23514'; END IF;
 END IF;
 IF NEW.eligibility_policy_version IS NOT NULL THEN
   PERFORM 1 FROM place_eligibility_policies WHERE country_id=territory AND version=NEW.eligibility_policy_version FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'Eligibility policy does not belong to place country' USING ERRCODE='23514'; END IF;
 END IF;
 IF NEW.publication_status='published' THEN
  PERFORM 1 FROM place_categories k JOIN category_groups cg ON cg.id=k.category_group_id
  WHERE k.id=NEW.category_id AND k.is_active AND cg.is_active FOR SHARE OF k,cg;
  IF NOT FOUND OR NOT (area_ok AND governor_ok AND country_ok) THEN RAISE EXCEPTION 'Published venue requires active verified classification and geography' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN NEW;
EXCEPTION WHEN no_data_found THEN RAISE EXCEPTION 'Invalid area or coordinates outside known territory' USING ERRCODE='23514';
END $$;
CREATE TRIGGER place_geography BEFORE INSERT OR UPDATE OF area_id,brand_id,category_id,eligibility_policy_version,latitude,longitude,publication_status ON places FOR EACH ROW EXECUTE FUNCTION v2_check_place();

CREATE FUNCTION v2_territory_boundary() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE parent_boundary geometry;
BEGIN
 IF NEW.boundary IS NOT NULL AND (ST_IsEmpty(NEW.boundary) OR NOT ST_IsValid(NEW.boundary)) THEN
   RAISE EXCEPTION 'Territory boundary is empty or invalid' USING ERRCODE='23514';
 END IF;
 IF TG_TABLE_NAME='areas' THEN
   SELECT boundary INTO parent_boundary FROM governorates WHERE id=NEW.governorate_id FOR SHARE;
 ELSIF TG_TABLE_NAME='governorates' THEN
   SELECT boundary INTO parent_boundary FROM countries WHERE id=NEW.country_id FOR SHARE;
 END IF;
 IF parent_boundary IS NOT NULL AND NEW.boundary IS NOT NULL AND NOT ST_Covers(parent_boundary,NEW.boundary) THEN
   RAISE EXCEPTION 'Child boundary extends beyond parent' USING ERRCODE='23514';
 END IF;
 IF TG_OP='UPDATE' THEN
   IF TG_TABLE_NAME='areas' THEN
    IF EXISTS (SELECT 1 FROM places WHERE area_id=NEW.id AND ((publication_status='published' AND NEW.status<>'verified') OR NOT ST_Covers(NEW.boundary, location))) THEN
     RAISE EXCEPTION 'Area update conflicts with assigned venues' USING ERRCODE='23514'; END IF;
   ELSIF TG_TABLE_NAME='governorates' THEN
    IF EXISTS (SELECT 1 FROM areas WHERE governorate_id=NEW.id AND NOT ST_Covers(NEW.boundary,boundary))
    OR EXISTS (SELECT 1 FROM places p JOIN areas a ON a.id=p.area_id WHERE a.governorate_id=NEW.id AND ((p.publication_status='published' AND NEW.status<>'verified') OR NOT ST_Covers(NEW.boundary,p.location))) THEN
     RAISE EXCEPTION 'Governorate update conflicts with assigned areas or venues' USING ERRCODE='23514'; END IF;
   ELSE
    IF EXISTS (SELECT 1 FROM governorates WHERE country_id=NEW.id AND NOT ST_Covers(NEW.boundary,boundary))
    OR EXISTS (SELECT 1 FROM places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id WHERE g.country_id=NEW.id AND ((p.publication_status='published' AND NOT NEW.is_active) OR NOT ST_Covers(NEW.boundary,p.location))) THEN
     RAISE EXCEPTION 'Country update conflicts with assigned territory or venues' USING ERRCODE='23514'; END IF;
   END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER area_boundary_guard BEFORE INSERT OR UPDATE OF boundary,status ON areas FOR EACH ROW EXECUTE FUNCTION v2_territory_boundary();
CREATE TRIGGER governorate_boundary_guard BEFORE INSERT OR UPDATE OF boundary,status ON governorates FOR EACH ROW EXECUTE FUNCTION v2_territory_boundary();
CREATE TRIGGER country_boundary_guard BEFORE INSERT OR UPDATE OF boundary,is_active ON countries FOR EACH ROW EXECUTE FUNCTION v2_territory_boundary();

CREATE FUNCTION v2_check_territory_reference() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE country uuid; desired uuid; source text;
BEGIN
 IF TG_TABLE_NAME='place_sync_regions' THEN
   SELECT country_id INTO desired FROM place_sync_runs WHERE id=NEW.run_id FOR SHARE;
   SELECT country_id INTO country FROM governorates WHERE id=NEW.governorate_id FOR SHARE;
 ELSIF TG_TABLE_NAME='place_import_candidates' THEN
   SELECT country_id,source_id INTO desired,source FROM place_sync_runs WHERE id=NEW.run_id FOR SHARE;
   IF source IS DISTINCT FROM NEW.source_id THEN RAISE EXCEPTION 'Candidate source differs from run' USING ERRCODE='23514'; END IF;
   IF NEW.matched_area_id IS NOT NULL AND NOT EXISTS (SELECT FROM areas a JOIN governorates g ON g.id=a.governorate_id WHERE a.id=NEW.matched_area_id AND g.country_id=desired) THEN
     RAISE EXCEPTION 'Candidate matched area outside run' USING ERRCODE='23514'; END IF;
   IF NEW.matched_place_id IS NULL THEN RETURN NEW; END IF;
   SELECT g.country_id INTO country FROM places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id WHERE p.id=NEW.matched_place_id FOR SHARE OF p;
 ELSIF TG_TABLE_NAME='meetup_preference_governorates' THEN
   SELECT country_id INTO desired FROM meetup_preferences WHERE meetup_session_id=NEW.meetup_session_id FOR SHARE;
   SELECT country_id INTO country FROM governorates WHERE id=NEW.governorate_id FOR SHARE;
 ELSE
   IF NEW.place_id IS NULL THEN RETURN NEW; END IF;
   desired:=NEW.country_id;
   SELECT g.country_id INTO country FROM places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id WHERE p.id=NEW.place_id FOR SHARE OF p;
 END IF;
 IF country IS DISTINCT FROM desired THEN RAISE EXCEPTION 'Cross-country link in %',TG_TABLE_NAME USING ERRCODE='23514'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER sync_region_country BEFORE INSERT OR UPDATE ON place_sync_regions FOR EACH ROW EXECUTE FUNCTION v2_check_territory_reference();
CREATE TRIGGER candidate_country BEFORE INSERT OR UPDATE ON place_import_candidates FOR EACH ROW EXECUTE FUNCTION v2_check_territory_reference();
CREATE TRIGGER preference_governorate_country BEFORE INSERT OR UPDATE ON meetup_preference_governorates FOR EACH ROW EXECUTE FUNCTION v2_check_territory_reference();
CREATE TRIGGER history_country BEFORE INSERT OR UPDATE ON place_eligibility_history FOR EACH ROW EXECUTE FUNCTION v2_check_territory_reference();
CREATE TRIGGER suppression_country BEFORE INSERT OR UPDATE ON place_suppressions FOR EACH ROW EXECUTE FUNCTION v2_check_territory_reference();


CREATE FUNCTION v2_check_catalog_parent() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_TABLE_NAME='brand_markets' THEN
  IF EXISTS (SELECT FROM places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
    WHERE p.brand_id=OLD.brand_id AND g.country_id=OLD.country_id) THEN
   RAISE EXCEPTION 'Brand market is in use' USING ERRCODE='23503'; END IF;
 ELSIF TG_TABLE_NAME='place_eligibility_policies' THEN
  IF EXISTS (SELECT FROM places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
    WHERE g.country_id=OLD.country_id AND p.eligibility_policy_version=OLD.version) THEN
   RAISE EXCEPTION 'Eligibility policy is in use' USING ERRCODE='23503'; END IF;
 ELSIF TG_TABLE_NAME='meetup_preferences' THEN
  IF EXISTS (SELECT FROM meetup_preference_governorates s JOIN governorates g ON g.id=s.governorate_id
    WHERE s.meetup_session_id=NEW.meetup_session_id AND g.country_id<>NEW.country_id) THEN
   RAISE EXCEPTION 'Remove incompatible governorate selections before changing country' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='places' THEN
  IF (SELECT g.country_id FROM areas a JOIN governorates g ON g.id=a.governorate_id WHERE a.id=OLD.area_id)
    IS DISTINCT FROM (SELECT g.country_id FROM areas a JOIN governorates g ON g.id=a.governorate_id WHERE a.id=NEW.area_id)
    AND (EXISTS (SELECT FROM place_suppressions WHERE place_id=OLD.id) OR EXISTS (SELECT FROM place_eligibility_history WHERE place_id=OLD.id)
      OR EXISTS (SELECT FROM place_import_candidates WHERE matched_place_id=OLD.id)) THEN
    RAISE EXCEPTION 'Country-specific evidence references this venue' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='place_categories' THEN
  IF (NOT NEW.is_active OR NOT (SELECT is_active FROM category_groups WHERE id=NEW.category_group_id FOR SHARE))
   AND EXISTS (SELECT FROM places WHERE category_id=NEW.id AND publication_status='published') THEN
   RAISE EXCEPTION 'Published venues use this category' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='category_groups' THEN
  IF NOT NEW.is_active AND EXISTS (SELECT FROM places p JOIN place_categories c ON c.id=p.category_id WHERE c.category_group_id=NEW.id AND p.publication_status='published') THEN
   RAISE EXCEPTION 'Published venues use this category group' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN CASE WHEN TG_OP='DELETE' THEN OLD ELSE NEW END;
END $$;
CREATE TRIGGER brand_market_in_use BEFORE UPDATE OF brand_id,country_id OR DELETE ON brand_markets FOR EACH ROW EXECUTE FUNCTION v2_check_catalog_parent();
CREATE TRIGGER place_policy_in_use BEFORE UPDATE OF country_id,version OR DELETE ON place_eligibility_policies FOR EACH ROW EXECUTE FUNCTION v2_check_catalog_parent();
CREATE TRIGGER preference_country_change BEFORE UPDATE OF country_id ON meetup_preferences FOR EACH ROW EXECUTE FUNCTION v2_check_catalog_parent();
CREATE TRIGGER evidence_country_change BEFORE UPDATE OF area_id ON places FOR EACH ROW EXECUTE FUNCTION v2_check_catalog_parent();
CREATE TRIGGER category_visible BEFORE UPDATE OF is_active,category_group_id ON place_categories FOR EACH ROW EXECUTE FUNCTION v2_check_catalog_parent();
CREATE TRIGGER category_group_visible BEFORE UPDATE OF is_active ON category_groups FOR EACH ROW EXECUTE FUNCTION v2_check_catalog_parent();

CREATE FUNCTION v2_check_media_attachment() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE asset_id uuid; expected text; check_rights boolean:=false; asset media_assets%ROWTYPE; venue uuid;
BEGIN
 IF TG_TABLE_NAME='users' THEN asset_id:=NEW.profile_media_id; expected:='profile';
 ELSIF TG_TABLE_NAME='groups' THEN asset_id:=NEW.profile_media_id; expected:='group';
 ELSIF TG_TABLE_NAME='brand_assets' THEN
  asset_id:=NEW.media_asset_id; expected:='brand_'||NEW.asset_type::text; check_rights:=NEW.is_active;
  IF NEW.is_active AND NEW.identity_status<>'verified' THEN RAISE EXCEPTION 'Active brand media requires verified identity' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='place_images' THEN asset_id:=NEW.media_asset_id; expected:='place_image'; check_rights:=NEW.publication_status='published';
 ELSE
  asset_id:=NEW.cover_media_id; expected:='place_image';
  IF TG_TABLE_NAME='outings' THEN venue:=NEW.selected_place_id; ELSE venue:=NEW.place_id; END IF;
  IF asset_id IS NOT NULL AND (TG_OP='INSERT' OR asset_id IS DISTINCT FROM OLD.cover_media_id)
   AND NOT EXISTS (SELECT FROM place_images WHERE place_id=venue AND media_asset_id=asset_id AND publication_status='published') THEN
    RAISE EXCEPTION 'Outing image must originate from the selected venue' USING ERRCODE='23514'; END IF;
 END IF;
 IF asset_id IS NULL THEN RETURN NEW; END IF;
 SELECT * INTO STRICT asset FROM media_assets WHERE id=asset_id FOR UPDATE;
 IF asset.purpose::text<>expected OR (check_rights AND (asset.status<>'ready' OR asset.visibility<>'public' OR NOT EXISTS
   (SELECT FROM media_provenance WHERE media_asset_id=asset_id AND rights_status='approved' AND availability_status='available'))) THEN
  RAISE EXCEPTION 'Asset purpose, rights or availability is incompatible' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER profile_asset BEFORE INSERT OR UPDATE OF profile_media_id ON users FOR EACH ROW EXECUTE FUNCTION v2_check_media_attachment();
CREATE TRIGGER group_asset BEFORE INSERT OR UPDATE OF profile_media_id ON groups FOR EACH ROW EXECUTE FUNCTION v2_check_media_attachment();
CREATE TRIGGER venue_asset BEFORE INSERT OR UPDATE ON place_images FOR EACH ROW EXECUTE FUNCTION v2_check_media_attachment();
CREATE TRIGGER brand_asset BEFORE INSERT OR UPDATE ON brand_assets FOR EACH ROW EXECUTE FUNCTION v2_check_media_attachment();
CREATE TRIGGER outing_asset BEFORE INSERT OR UPDATE OF cover_media_id ON outings FOR EACH ROW EXECUTE FUNCTION v2_check_media_attachment();
CREATE TRIGGER option_asset BEFORE INSERT OR UPDATE OF cover_media_id ON outing_vote_options FOR EACH ROW EXECUTE FUNCTION v2_check_media_attachment();
CREATE TRIGGER media_purpose_locked BEFORE UPDATE OF purpose ON media_assets FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('purpose');
CREATE TRIGGER provenance_asset_locked BEFORE UPDATE OF media_asset_id ON media_provenance FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('media_asset_id');
CREATE FUNCTION v2_media_rights_changed() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE asset_id uuid;
BEGIN
 IF TG_TABLE_NAME='media_assets' THEN asset_id:=NEW.id; ELSE asset_id:=OLD.media_asset_id; END IF;
 PERFORM 1 FROM media_assets WHERE id=asset_id FOR UPDATE;
 IF EXISTS (SELECT FROM media_assets a WHERE a.id=asset_id AND (a.status<>'ready' OR a.visibility<>'public' OR NOT EXISTS
   (SELECT FROM media_provenance m WHERE m.media_asset_id=a.id AND m.rights_status='approved' AND m.availability_status='available'))) THEN
  UPDATE place_images SET publication_status='draft' WHERE media_asset_id=asset_id AND publication_status='published';
  UPDATE brand_assets SET is_active=false WHERE media_asset_id=asset_id AND is_active;
 END IF;
 RETURN NULL;
END $$;
CREATE TRIGGER provenance_rights_changed AFTER UPDATE OR DELETE ON media_provenance FOR EACH ROW EXECUTE FUNCTION v2_media_rights_changed();
CREATE TRIGGER asset_availability_changed AFTER UPDATE OF status,visibility ON media_assets FOR EACH ROW EXECUTE FUNCTION v2_media_rights_changed();

-- The per-place lock also serializes inserts on adjacent weekdays and exception dates.
CREATE FUNCTION v2_opening_span(d integer, t time, u time, overnight boolean) RETURNS numrange
LANGUAGE sql IMMUTABLE STRICT AS $$ SELECT numrange(d::numeric*86400 + extract(epoch FROM t),
 (d::numeric+overnight::integer)*86400 + extract(epoch FROM u),'[)') $$;
CREATE FUNCTION v2_check_hours() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE venue uuid; day_number integer; span numrange; open_day boolean; conflict boolean;
BEGIN
 IF NEW.closes_next_day AND NEW.closes_at>NEW.opens_at OR NOT NEW.closes_next_day AND NEW.closes_at<=NEW.opens_at THEN
  RAISE EXCEPTION 'Opening interval must be greater than zero and at most 24 hours' USING ERRCODE='23514'; END IF;
 IF TG_TABLE_NAME='place_opening_intervals' THEN
  venue:=NEW.place_id;
  SELECT day_status='open' INTO open_day FROM place_opening_days WHERE place_id=venue AND weekday=NEW.weekday FOR SHARE;
  day_number:=array_position(ARRAY['monday','tuesday','wednesday','thursday','friday','saturday','sunday'],NEW.weekday::text)-1;
  span:=v2_opening_span(day_number,NEW.opens_at,NEW.closes_at,NEW.closes_next_day);
  PERFORM 1 FROM places WHERE id=venue FOR UPDATE;
  SELECT EXISTS (SELECT FROM place_opening_intervals i CROSS JOIN (VALUES (-7),(0),(7)) AS offset_days(n)
    WHERE i.place_id=venue AND i.id<>NEW.id AND v2_opening_span(
     array_position(ARRAY['monday','tuesday','wednesday','thursday','friday','saturday','sunday'],i.weekday::text)-1+n,
     i.opens_at,i.closes_at,i.closes_next_day) && span) INTO conflict;
 ELSE
  SELECT place_id,local_date-date '2000-01-01',day_status='open' INTO venue,day_number,open_day
    FROM place_opening_exceptions WHERE id=NEW.exception_id FOR SHARE;
  PERFORM 1 FROM places WHERE id=venue FOR UPDATE;
  span:=v2_opening_span(day_number,NEW.opens_at,NEW.closes_at,NEW.closes_next_day);
  SELECT EXISTS (SELECT FROM place_exception_intervals i JOIN place_opening_exceptions e ON e.id=i.exception_id
   WHERE e.place_id=venue AND i.id<>NEW.id AND v2_opening_span(e.local_date-date '2000-01-01',i.opens_at,i.closes_at,i.closes_next_day) && span) INTO conflict;
 END IF;
 IF open_day IS NOT TRUE OR conflict THEN RAISE EXCEPTION 'Intervals overlap or parent day is not open' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER regular_hours_guard BEFORE INSERT OR UPDATE ON place_opening_intervals FOR EACH ROW EXECUTE FUNCTION v2_check_hours();
CREATE TRIGGER exception_hours_guard BEFORE INSERT OR UPDATE ON place_exception_intervals FOR EACH ROW EXECUTE FUNCTION v2_check_hours();
CREATE FUNCTION v2_check_day_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_TABLE_NAME='place_opening_days' THEN
  IF NEW.day_status<>'open' AND EXISTS (SELECT FROM place_opening_intervals WHERE place_id=OLD.place_id AND weekday=OLD.weekday) THEN
   RAISE EXCEPTION 'Remove intervals before closing a regular day' USING ERRCODE='23514'; END IF;
 ELSE
  IF (NEW.day_status<>'open' OR (NEW.local_date,NEW.place_id) IS DISTINCT FROM (OLD.local_date,OLD.place_id)) AND EXISTS
   (SELECT FROM place_exception_intervals WHERE exception_id=OLD.id) THEN RAISE EXCEPTION 'Remove intervals before moving or closing exception' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER regular_day_change BEFORE UPDATE ON place_opening_days FOR EACH ROW EXECUTE FUNCTION v2_check_day_change();
CREATE TRIGGER exception_day_change BEFORE UPDATE ON place_opening_exceptions FOR EACH ROW EXECUTE FUNCTION v2_check_day_change();

-- Each visible review contributes a delta within the same transaction. Concurrent updates
-- serialize on the statistics row rather than replacing a tally with a stale snapshot.
CREATE FUNCTION v2_rating_delta(venue uuid, stars smallint, written boolean, delta integer) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 IF delta=1 THEN
  INSERT INTO place_rating_statistics(place_id,rating_sum,rating_count,written_review_count,one_star_count,two_star_count,three_star_count,four_star_count,five_star_count,updated_at)
  VALUES(venue,stars,1,written::int,(stars=1)::int,(stars=2)::int,(stars=3)::int,(stars=4)::int,(stars=5)::int,now())
  ON CONFLICT(place_id) DO UPDATE SET rating_sum=place_rating_statistics.rating_sum+excluded.rating_sum,
  rating_count=place_rating_statistics.rating_count+1,written_review_count=place_rating_statistics.written_review_count+excluded.written_review_count,
  one_star_count=place_rating_statistics.one_star_count+excluded.one_star_count,two_star_count=place_rating_statistics.two_star_count+excluded.two_star_count,
  three_star_count=place_rating_statistics.three_star_count+excluded.three_star_count,four_star_count=place_rating_statistics.four_star_count+excluded.four_star_count,
  five_star_count=place_rating_statistics.five_star_count+excluded.five_star_count,updated_at=now();
 ELSE
  UPDATE place_rating_statistics SET rating_sum=rating_sum-stars,rating_count=rating_count-1,written_review_count=written_review_count-written::int,
  one_star_count=one_star_count-(stars=1)::int,two_star_count=two_star_count-(stars=2)::int,three_star_count=three_star_count-(stars=3)::int,
  four_star_count=four_star_count-(stars=4)::int,five_star_count=five_star_count-(stars=5)::int,updated_at=now() WHERE place_id=venue;
 END IF;
END $$;
CREATE FUNCTION v2_review_changed() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP<>'INSERT' AND OLD.moderation_status='visible' THEN PERFORM v2_rating_delta(OLD.place_id,OLD.rating,nullif(btrim(OLD.review_text),'') IS NOT NULL,-1); END IF;
 IF TG_OP<>'DELETE' AND NEW.moderation_status='visible' THEN PERFORM v2_rating_delta(NEW.place_id,NEW.rating,nullif(btrim(NEW.review_text),'') IS NOT NULL,1); END IF;
 RETURN NULL;
END $$;
CREATE TRIGGER review_statistics AFTER INSERT OR UPDATE OR DELETE ON place_reviews FOR EACH ROW EXECUTE FUNCTION v2_review_changed();


CREATE FUNCTION v2_can_participate(outing uuid, person text) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT EXISTS (SELECT FROM outing_participants p JOIN outings o ON o.id=p.outing_id JOIN users u ON u.id=p.user_id
 WHERE p.outing_id=outing AND p.user_id=person AND u.status='active' AND p.status='accepted'
 AND CASE p.participation_source WHEN 'creator' THEN o.created_by=person
 WHEN 'group_membership' THEN EXISTS(SELECT FROM group_members m WHERE m.group_id=o.group_id AND m.user_id=person)
 ELSE true END)
$$;
CREATE FUNCTION v2_participant_guard() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE host text; grp uuid;
BEGIN
 SELECT created_by,group_id INTO host,grp FROM outings WHERE id=NEW.outing_id FOR SHARE;
 IF (NEW.participation_source='creator')<>(host=NEW.user_id) OR (NEW.participation_source='creator' AND NEW.status<>'accepted') THEN
  RAISE EXCEPTION 'Outing creator participation is inconsistent' USING ERRCODE='23514'; END IF;
 IF NEW.status IN ('pending','accepted') AND NEW.participation_source='group_membership' THEN
  PERFORM 1 FROM group_members WHERE group_id=grp AND user_id=NEW.user_id FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Outing group participant requires current membership' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER participant_entitlement BEFORE INSERT OR UPDATE ON outing_participants FOR EACH ROW EXECUTE FUNCTION v2_participant_guard();
CREATE TRIGGER outing_scope_immutable BEFORE UPDATE OF group_id,created_by ON outings FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('group_id','created_by');
CREATE FUNCTION v2_published_event_guests() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE outing uuid;
BEGIN
 IF TG_TABLE_NAME='outings' THEN outing:=NEW.id; ELSE outing:=OLD.outing_id; END IF;
 IF EXISTS (SELECT FROM outings WHERE id=outing AND outing_type='special_event' AND group_id IS NULL AND status IN ('voting','confirmed')) AND NOT EXISTS
 (SELECT FROM outing_participants p WHERE p.outing_id=outing AND p.participation_source='explicit_invitation' AND p.status IN ('pending','accepted')) THEN
  RAISE EXCEPTION 'Published standalone event requires invitees' USING ERRCODE='23514'; END IF;
 RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER published_event_invitees AFTER INSERT OR UPDATE ON outings DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION v2_published_event_guests();
CREATE CONSTRAINT TRIGGER published_event_invitees_removed AFTER UPDATE OR DELETE ON outing_participants DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION v2_published_event_guests();

CREATE FUNCTION v2_check_outing_activity() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE person text; outing outings%ROWTYPE; round outing_voting_rounds%ROWTYPE;
BEGIN
 IF TG_TABLE_NAME='chat_messages' THEN person:=NEW.sender_id; ELSE person:=NEW.user_id; END IF;
 IF TG_TABLE_NAME='departure_reminders' THEN
  IF NEW.status IN ('cancelled','stale','failed','skipped') THEN RETURN NEW; END IF;
 END IF;
 SELECT * INTO STRICT outing FROM outings WHERE id=NEW.outing_id FOR SHARE;
 PERFORM 1 FROM outing_participants WHERE outing_id=NEW.outing_id AND user_id=person FOR SHARE;
 IF NOT v2_can_participate(NEW.outing_id,person) THEN RAISE EXCEPTION 'Current accepted participation required' USING ERRCODE='23514'; END IF;
 IF TG_TABLE_NAME='outing_votes' THEN
  SELECT * INTO round FROM outing_voting_rounds WHERE outing_id=NEW.outing_id AND round_number=NEW.round_number FOR SHARE;
  IF outing.status<>'voting' OR outing.current_round_number IS DISTINCT FROM NEW.round_number OR round.status IS DISTINCT FROM 'active'
   OR clock_timestamp()<round.starts_at OR clock_timestamp()>=round.ends_at THEN
   RAISE EXCEPTION 'Ballots require an active current round within its deadline' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='chat_messages' THEN
  IF outing.status NOT IN ('draft','voting','confirmed') OR outing.scheduled_at+interval '2 hours'<=clock_timestamp() THEN
    RAISE EXCEPTION 'Outing chat is closed' USING ERRCODE='23514'; END IF;
  IF TG_OP='INSERT' THEN NEW.sent_at:=statement_timestamp();
  ELSE
   IF OLD.deleted_at IS NOT NULL OR (NEW.deleted_at IS NULL AND NEW.text IS DISTINCT FROM OLD.text AND OLD.sent_at+interval '60 seconds'<=clock_timestamp()) THEN
     RAISE EXCEPTION 'Message is deleted or edit window expired' USING ERRCODE='23514'; END IF;
   IF NEW.deleted_at IS NOT NULL THEN NEW.text:=NULL; NEW.deleted_at:=statement_timestamp();
   ELSIF NEW.text IS DISTINCT FROM OLD.text THEN NEW.edited_at:=statement_timestamp(); END IF;
  END IF;
  IF NEW.deleted_at IS NULL AND nullif(btrim(NEW.text),'') IS NULL THEN RAISE EXCEPTION 'Message has no text' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='outing_attendance' THEN
  IF person=outing.created_by AND NEW.status<>'going' THEN RAISE EXCEPTION 'Outing creator attendance must be going' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER ballot_eligibility BEFORE INSERT OR UPDATE ON outing_votes FOR EACH ROW EXECUTE FUNCTION v2_check_outing_activity();
CREATE TRIGGER attendance_eligibility BEFORE INSERT OR UPDATE ON outing_attendance FOR EACH ROW EXECUTE FUNCTION v2_check_outing_activity();
CREATE TRIGGER arrival_eligibility BEFORE INSERT OR UPDATE ON outing_arrivals FOR EACH ROW EXECUTE FUNCTION v2_check_outing_activity();
CREATE TRIGGER message_eligibility BEFORE INSERT OR UPDATE ON chat_messages FOR EACH ROW EXECUTE FUNCTION v2_check_outing_activity();
CREATE TRIGGER message_identity BEFORE UPDATE ON chat_messages FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('sender_id','outing_id','sent_at','client_message_id');
CREATE TRIGGER reminder_eligibility BEFORE INSERT OR UPDATE ON departure_reminders FOR EACH ROW EXECUTE FUNCTION v2_check_outing_activity();
CREATE FUNCTION v2_winning_snapshot() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE opt outing_vote_options%ROWTYPE; current_outing outings%ROWTYPE; outing_id_to_check uuid;
BEGIN
 IF TG_TABLE_NAME='outings' THEN
  outing_id_to_check:=NEW.id;
  IF TG_OP='UPDATE' AND OLD.resolved_at IS NOT NULL AND NEW.winning_option_id IS DISTINCT FROM OLD.winning_option_id THEN
   RAISE EXCEPTION 'Resolved winner cannot be replaced' USING ERRCODE='23514'; END IF;
 ELSE outing_id_to_check:=NEW.outing_id; END IF;
 SELECT * INTO current_outing FROM outings WHERE id=outing_id_to_check;
 IF current_outing.winning_option_id IS NOT NULL THEN
  SELECT * INTO STRICT opt FROM outing_vote_options WHERE id=current_outing.winning_option_id AND outing_id=current_outing.id FOR SHARE;
  IF NOT EXISTS (SELECT FROM outing_voting_round_options WHERE outing_id=current_outing.id AND round_number=current_outing.current_round_number AND option_id=opt.id) THEN
   RAISE EXCEPTION 'Winner must be a candidate of the final round' USING ERRCODE='23514'; END IF;
  IF (current_outing.selected_place_id,current_outing.location_name,current_outing.location_address,current_outing.location_area_name,current_outing.location_category_id,current_outing.location_latitude,current_outing.location_longitude,current_outing.cover_media_id)
    IS DISTINCT FROM (opt.place_id,opt.snapshot_name,opt.snapshot_address,opt.snapshot_area,opt.category_id,opt.latitude,opt.longitude,opt.cover_media_id) THEN
    RAISE EXCEPTION 'Resolved destination differs from winning option snapshot' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN NEW;
END $$;
-- Defer snapshot comparison so simultaneous ON DELETE SET NULL revisions on the outing and option can finish.
CREATE CONSTRAINT TRIGGER winning_snapshot AFTER INSERT OR UPDATE ON outings DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION v2_winning_snapshot();
CREATE CONSTRAINT TRIGGER winning_option_snapshot AFTER UPDATE ON outing_vote_options DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION v2_winning_snapshot();

-- The deadline worker may call this repeatedly. A tie, including zero total votes, leaves a closed
-- ballot awaiting a creator decision. Single-option outings retain the explicit confirmation path.
CREATE FUNCTION v2_close_voting(outing uuid) RETURNS void LANGUAGE plpgsql AS $$
DECLARE o outings%ROWTYPE; r outing_voting_rounds%ROWTYPE; candidate outing_vote_options%ROWTYPE; leaders uuid[]; highest bigint; option_count bigint;
BEGIN
 SELECT * INTO o FROM outings WHERE id=outing FOR UPDATE;
 IF NOT FOUND OR o.status<>'voting' OR o.current_round_number IS NULL THEN RETURN; END IF;
 SELECT * INTO r FROM outing_voting_rounds WHERE outing_id=o.id AND round_number=o.current_round_number FOR UPDATE;
 IF r.status<>'active' OR r.ends_at>clock_timestamp() THEN RETURN; END IF;
 WITH tallies AS (SELECT op.option_id,count(v.user_id) votes FROM outing_voting_round_options op
   LEFT JOIN outing_votes v USING (outing_id,round_number,option_id)
   WHERE op.outing_id=o.id AND op.round_number=r.round_number GROUP BY op.option_id),
 ranked AS (SELECT *,max(votes) OVER() AS top_votes FROM tallies)
 SELECT array_agg(option_id ORDER BY option_id) FILTER(WHERE votes=top_votes),max(top_votes),count(*) INTO leaders,highest,option_count FROM ranked;
 IF option_count<2 THEN RETURN; END IF;
 UPDATE outing_voting_rounds SET status='closed',closed_at=clock_timestamp(),close_reason=CASE WHEN highest=0 THEN 'zero_votes'
   WHEN cardinality(leaders)>1 THEN 'tie' ELSE 'unique_winner' END::text::outing_voting_rounds_close_reason
   WHERE outing_id=o.id AND round_number=r.round_number;
 IF cardinality(leaders)=1 AND highest>0 THEN
   SELECT * INTO STRICT candidate FROM outing_vote_options WHERE id=leaders[1];
   UPDATE outings SET status='confirmed',winning_option_id=candidate.id,resolved_at=clock_timestamp(),resolution_method='highest_votes',
     selected_place_id=candidate.place_id,location_name=candidate.snapshot_name,location_address=candidate.snapshot_address,
     location_area_name=candidate.snapshot_area,location_category_id=candidate.category_id,location_latitude=candidate.latitude,
     location_longitude=candidate.longitude,cover_media_id=candidate.cover_media_id WHERE id=o.id;
 END IF;
END $$;

CREATE FUNCTION v2_invitation_acceptance() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.status='accepted' AND (TG_OP='INSERT' OR OLD.status IS DISTINCT FROM NEW.status) THEN
  IF NEW.invitee_user_id IS NULL OR NEW.expires_at<=clock_timestamp() OR NOT EXISTS
    (SELECT FROM users WHERE id=NEW.invitee_user_id AND phone=NEW.invited_phone AND status='active' FOR SHARE) THEN
   RAISE EXCEPTION 'Invitation acceptance requires an active matching account before expiry' USING ERRCODE='23514'; END IF;
  INSERT INTO group_members(group_id,user_id,joined_at) VALUES(NEW.group_id,NEW.invitee_user_id,now()) ON CONFLICT DO NOTHING;
  NEW.resolved_at:=now();
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER accept_invitation BEFORE INSERT OR UPDATE OF status ON group_invitations FOR EACH ROW EXECUTE FUNCTION v2_invitation_acceptance();


CREATE FUNCTION v2_session_access(session_id uuid, person text) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT EXISTS (SELECT FROM meetup_sessions s JOIN users u ON u.id=person WHERE s.id=session_id AND u.status='active'
 AND (s.group_id IS NULL OR EXISTS(SELECT FROM group_members g WHERE g.group_id=s.group_id AND g.user_id=person))
 AND (s.outing_id IS NULL OR v2_can_participate(s.outing_id,person))
 AND (s.group_id IS NOT NULL OR s.created_by_user_id=person OR EXISTS(SELECT FROM meetup_participants p WHERE p.meetup_session_id=s.id AND p.user_id=person AND p.participation_status='accepted')))
$$;
CREATE FUNCTION v2_session_context() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE grp uuid;
BEGIN
 IF TG_TABLE_NAME='meetup_sessions' THEN
  IF NEW.outing_id IS NOT NULL THEN
   SELECT group_id INTO grp FROM outings WHERE id=NEW.outing_id FOR SHARE;
   IF grp IS DISTINCT FROM NEW.group_id OR NOT v2_can_participate(NEW.outing_id,NEW.created_by_user_id) THEN
    RAISE EXCEPTION 'Invalid session outing scope' USING ERRCODE='23514'; END IF;
  END IF;
  IF NEW.group_id IS NOT NULL AND NOT EXISTS(SELECT FROM group_members WHERE group_id=NEW.group_id AND user_id=NEW.created_by_user_id FOR SHARE) THEN
   RAISE EXCEPTION 'Group session creator must be a member' USING ERRCODE='23514'; END IF;
 ELSE
  SELECT group_id INTO grp FROM meetup_sessions WHERE id=NEW.meetup_session_id FOR SHARE;
  IF NEW.user_id IS NOT NULL AND grp IS NOT NULL AND NEW.participation_status IN ('pending','accepted') AND NOT EXISTS
    (SELECT FROM group_members WHERE group_id=grp AND user_id=NEW.user_id FOR SHARE) THEN RAISE EXCEPTION 'Group participant must be a current member' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER session_context BEFORE INSERT ON meetup_sessions FOR EACH ROW EXECUTE FUNCTION v2_session_context();
CREATE TRIGGER meetup_participant_context BEFORE INSERT OR UPDATE ON meetup_participants FOR EACH ROW EXECUTE FUNCTION v2_session_context();

CREATE FUNCTION v2_routing_allowed(participant uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT coalesce((SELECT p.participation_status='accepted' AND p.location_status='available' AND s.status='active' AND s.expires_at>statement_timestamp()
  AND CASE WHEN p.participant_type='manual' THEN p.manual_latitude IS NOT NULL AND p.location_expires_at>statement_timestamp()
  ELSE v2_session_access(s.id,p.user_id) AND gp.routing_usage_override IS DISTINCT FROM false AND CASE WHEN ov.id IS NOT NULL
   THEN ov.consent_policy_version='private-routing-v1' AND (ov.source_type<>'default_location' OR d.user_id IS NOT NULL)
   ELSE d.user_id IS NOT NULL AND CASE WHEN gp.routing_usage_override IS NOT NULL THEN gp.routing_usage_override
    AND gp.policy_version='smart-meetup-location-v1' AND gp.consent_at<=statement_timestamp()
   ELSE pr.automatic_routing_usage AND pr.consent_policy_version='smart-meetup-location-v1' AND pr.consent_at<=statement_timestamp() END END END
 FROM meetup_participants p JOIN meetup_sessions s ON s.id=p.meetup_session_id
 LEFT JOIN user_location_privacy pr ON pr.user_id=p.user_id LEFT JOIN group_location_privacy_overrides gp ON gp.group_id=s.group_id AND gp.user_id=p.user_id
 LEFT JOIN default_starting_locations d ON d.user_id=p.user_id
 LEFT JOIN starting_location_overrides ov ON ov.meetup_session_id=s.id AND ov.user_id=p.user_id AND ov.expires_at>statement_timestamp()
 WHERE p.id=participant), false)
$$;
CREATE FUNCTION v2_check_routing_context() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE calc meetup_calculations%ROWTYPE; sess meetup_sessions%ROWTYPE; p meetup_participants%ROWTYPE; member meetup_calculation_participants%ROWTYPE;
 rec meetup_recommendations%ROWTYPE; search meetup_discovery_searches%ROWTYPE; batch meetup_discovery_batches%ROWTYPE; guard_version uuid;
BEGIN
 IF TG_TABLE_NAME='meetup_calculation_participants' THEN
  SELECT * INTO STRICT calc FROM meetup_calculations WHERE id=NEW.calculation_id FOR SHARE;
  SELECT * INTO STRICT p FROM meetup_participants WHERE id=NEW.participant_id FOR SHARE;
  SELECT * INTO STRICT sess FROM meetup_sessions WHERE id=calc.meetup_session_id FOR SHARE;
  IF p.meetup_session_id<>calc.meetup_session_id THEN RAISE EXCEPTION 'Participant belongs to another session' USING ERRCODE='23514'; END IF;
  IF NEW.routing_status='included' THEN
   IF p.user_id IS NOT NULL THEN SELECT authorization_revision INTO guard_version FROM user_location_privacy WHERE user_id=p.user_id FOR SHARE; END IF;
   IF NOT v2_routing_allowed(p.id) OR sess.input_version<>calc.input_version OR calc.expires_at<=clock_timestamp()
      OR (p.user_id IS NOT NULL AND (guard_version IS NULL OR NEW.authorization_revision IS DISTINCT FROM guard_version)) THEN
    RAISE EXCEPTION 'Current routing consent, inputs and revision are required' USING ERRCODE='23514'; END IF;
  END IF;
 ELSIF TG_TABLE_NAME='meetup_travel_estimates' THEN
  SELECT * INTO STRICT rec FROM meetup_recommendations WHERE id=NEW.recommendation_id FOR SHARE;
  SELECT * INTO member FROM meetup_calculation_participants WHERE calculation_id=rec.calculation_id AND participant_id=NEW.participant_id FOR SHARE;
  IF NOT FOUND OR (NEW.route_status='available' AND (member.routing_status<>'included' OR member.transport_mode<>NEW.transport_mode OR NOT v2_routing_allowed(NEW.participant_id) OR NEW.transport_mode::text='METRO')) THEN
    RAISE EXCEPTION 'Estimate requires participant and authorized supported mode in this calculation' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='meetup_discovery_batches' THEN
  SELECT * INTO STRICT search FROM meetup_discovery_searches WHERE id=NEW.search_id FOR SHARE;
  IF NEW.previous_batch_id IS NOT NULL AND NOT EXISTS (SELECT FROM meetup_discovery_batches b WHERE b.id=NEW.previous_batch_id AND b.search_id=NEW.search_id AND b.sequence<NEW.sequence FOR SHARE) THEN
   RAISE EXCEPTION 'Invalid preceding search batch' USING ERRCODE='23514'; END IF;
  IF NEW.calculation_id IS NOT NULL AND NOT EXISTS (SELECT FROM meetup_calculations c WHERE c.id=NEW.calculation_id AND c.meetup_session_id=search.meetup_session_id AND c.input_version=search.input_version FOR SHARE) THEN
   RAISE EXCEPTION 'Batch calculation belongs to different inputs' USING ERRCODE='23514'; END IF;
  IF TG_OP='UPDATE' AND NEW.calculation_id IS DISTINCT FROM OLD.calculation_id AND EXISTS
   (SELECT FROM meetup_discovery_results WHERE batch_id=OLD.id) THEN RAISE EXCEPTION 'Batch already has results' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='meetup_discovery_results' THEN
  SELECT * INTO STRICT batch FROM meetup_discovery_batches WHERE id=NEW.batch_id FOR SHARE;
  SELECT * INTO STRICT rec FROM meetup_recommendations WHERE id=NEW.recommendation_id FOR SHARE;
  IF batch.search_id<>NEW.search_id OR batch.calculation_id IS DISTINCT FROM rec.calculation_id OR rec.place_id<>NEW.place_id THEN
   RAISE EXCEPTION 'Search result does not match batch, calculation and venue' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='meetup_discovery_searches' THEN
  SELECT * INTO STRICT sess FROM meetup_sessions WHERE id=NEW.meetup_session_id FOR SHARE;
  IF NOT v2_session_access(sess.id,NEW.requester_id) OR sess.status<>'active' OR sess.expires_at<=clock_timestamp() OR NEW.input_version<>sess.input_version THEN
   RAISE EXCEPTION 'Search requires current authorized session' USING ERRCODE='23514'; END IF;
 ELSIF TG_TABLE_NAME='meetup_calculations' THEN
  SELECT * INTO sess FROM meetup_sessions WHERE id=NEW.meetup_session_id FOR SHARE;
  IF sess.status<>'active' OR sess.input_version<>NEW.input_version OR sess.expires_at<=clock_timestamp() THEN
   RAISE EXCEPTION 'Calculation inputs are stale' USING ERRCODE='23514'; END IF;
  NEW.expires_at:=least(NEW.expires_at,sess.expires_at);
 ELSE
  IF NOT EXISTS(SELECT FROM discoverable_places WHERE id=NEW.place_id) THEN RAISE EXCEPTION 'Recommendation requires a discoverable venue' USING ERRCODE='23514'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER calculation_context BEFORE INSERT ON meetup_calculations FOR EACH ROW EXECUTE FUNCTION v2_check_routing_context();
CREATE TRIGGER calculation_participant_context BEFORE INSERT OR UPDATE ON meetup_calculation_participants FOR EACH ROW EXECUTE FUNCTION v2_check_routing_context();
CREATE TRIGGER estimate_context BEFORE INSERT OR UPDATE ON meetup_travel_estimates FOR EACH ROW EXECUTE FUNCTION v2_check_routing_context();
CREATE TRIGGER search_context BEFORE INSERT ON meetup_discovery_searches FOR EACH ROW EXECUTE FUNCTION v2_check_routing_context();
CREATE TRIGGER batch_context BEFORE INSERT OR UPDATE OF calculation_id,search_id,sequence,previous_batch_id ON meetup_discovery_batches FOR EACH ROW EXECUTE FUNCTION v2_check_routing_context();
CREATE TRIGGER result_context BEFORE INSERT OR UPDATE ON meetup_discovery_results FOR EACH ROW EXECUTE FUNCTION v2_check_routing_context();
CREATE TRIGGER recommendation_visible BEFORE INSERT OR UPDATE OF place_id ON meetup_recommendations FOR EACH ROW EXECUTE FUNCTION v2_check_routing_context();

-- Readers must use this view (or equivalent authorization filtering) even if the purge worker
-- is delayed. An expired temporary authorization must invalidate old output, including when
-- the account would qualify under a different consent after that override expires.
CREATE VIEW current_meetup_calculations AS SELECT c.* FROM meetup_calculations c JOIN meetup_sessions s ON s.id=c.meetup_session_id
 WHERE s.status='active' AND c.status IN ('ready','partial') AND s.input_version=c.input_version
 AND least(s.expires_at,c.expires_at)>statement_timestamp() AND NOT EXISTS
 (SELECT FROM meetup_calculation_participants cp WHERE cp.calculation_id=c.id AND cp.routing_status='included' AND NOT v2_routing_allowed(cp.participant_id));
CREATE FUNCTION v2_bound_cache_lifetime() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE until_time timestamptz;
BEGIN
 IF NEW.routing_status='included' THEN
   SELECT least(p.location_expires_at,ov.expires_at) INTO until_time FROM meetup_participants p LEFT JOIN starting_location_overrides ov
   ON ov.user_id=p.user_id AND ov.meetup_session_id=p.meetup_session_id AND ov.expires_at>statement_timestamp() WHERE p.id=NEW.participant_id;
   IF until_time IS NOT NULL THEN UPDATE meetup_calculations SET expires_at=least(expires_at,until_time) WHERE id=NEW.calculation_id; END IF;
 END IF; RETURN NULL;
END $$;
CREATE TRIGGER bound_calculation_lifetime AFTER INSERT OR UPDATE ON meetup_calculation_participants FOR EACH ROW EXECUTE FUNCTION v2_bound_cache_lifetime();

CREATE FUNCTION v2_invalidate_session_outputs() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 UPDATE meetup_calculations SET status='stale',shared_area=NULL WHERE meetup_session_id=NEW.id AND status<>'stale';
 DELETE FROM meetup_travel_estimates e USING meetup_recommendations r,meetup_calculations c
   WHERE e.recommendation_id=r.id AND r.calculation_id=c.id AND c.meetup_session_id=NEW.id AND c.status='stale';
 UPDATE meetup_discovery_searches SET status='superseded' WHERE meetup_session_id=NEW.id AND status NOT IN ('superseded','expired','cancelled');
 RETURN NULL;
END $$;
CREATE TRIGGER invalidate_session_outputs AFTER UPDATE OF input_version,status ON meetup_sessions FOR EACH ROW
 WHEN (NEW.input_version IS DISTINCT FROM OLD.input_version OR NEW.status IS DISTINCT FROM OLD.status) EXECUTE FUNCTION v2_invalidate_session_outputs();

CREATE FUNCTION v2_stale_reminders(person text, outing uuid) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 WITH stale AS (UPDATE departure_reminders SET status='stale' WHERE (person IS NULL OR user_id=person) AND (outing IS NULL OR outing_id=outing)
  AND status IN ('pending','processing') RETURNING notification_event_id)
 UPDATE notification_events SET status='cancelled',lease_token=NULL,lease_expires_at=NULL
 WHERE id IN(SELECT notification_event_id FROM stale) AND status IN ('pending','processing');
END $$;
CREATE FUNCTION v2_input_change() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE row_data jsonb; person text; session_id uuid; outing uuid; grp uuid;
BEGIN
 row_data:=CASE WHEN TG_OP='DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END;
 person:=row_data->>'user_id'; session_id:=(row_data->>'meetup_session_id')::uuid; outing:=(row_data->>'outing_id')::uuid; grp:=(row_data->>'group_id')::uuid;
 IF TG_TABLE_NAME='users' THEN person:=NEW.id; END IF;
 IF TG_TABLE_NAME='outings' THEN outing:=NEW.id; grp:=NULL; END IF;
 IF TG_TABLE_NAME='group_members' AND TG_OP='DELETE' THEN
  UPDATE outing_participants p SET status='revoked' FROM outings o WHERE p.outing_id=o.id AND o.group_id=grp AND p.user_id=person
   AND p.participation_source='group_membership' AND p.status IN ('pending','accepted');
  UPDATE meetup_participants p SET participation_status='removed',location_status='unavailable' FROM meetup_sessions s
   WHERE s.id=p.meetup_session_id AND s.group_id=grp AND p.user_id=person AND p.participation_status IN ('pending','accepted');
 END IF;
 IF session_id IS NOT NULL THEN
  UPDATE meetup_sessions SET input_version=input_version+1,input_fingerprint=NULL WHERE id=session_id AND status='active';
 ELSIF outing IS NOT NULL THEN
  UPDATE meetup_sessions SET input_version=input_version+1,input_fingerprint=NULL WHERE outing_id=outing AND status='active';
 ELSIF person IS NOT NULL THEN
  UPDATE meetup_sessions s SET input_version=input_version+1,input_fingerprint=NULL WHERE s.status='active' AND (grp IS NULL OR s.group_id=grp)
   AND (s.created_by_user_id=person OR EXISTS(SELECT FROM meetup_participants p WHERE p.meetup_session_id=s.id AND p.user_id=person));
 END IF;
 IF session_id IS NULL AND (outing IS NOT NULL OR person IS NOT NULL) THEN PERFORM v2_stale_reminders(person,outing); END IF;
 RETURN NULL;
END $$;
CREATE FUNCTION v2_privacy_revision() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN NEW.authorization_revision:=gen_random_uuid(); RETURN NEW; END $$;
CREATE TRIGGER privacy_version BEFORE UPDATE ON user_location_privacy FOR EACH ROW EXECUTE FUNCTION v2_privacy_revision();
CREATE TRIGGER account_inputs AFTER UPDATE OF default_transport_mode,status ON users FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER global_privacy_inputs AFTER INSERT OR UPDATE OR DELETE ON user_location_privacy FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER group_privacy_inputs AFTER INSERT OR UPDATE OR DELETE ON group_location_privacy_overrides FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER members_inputs AFTER INSERT OR DELETE ON group_members FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER saved_location_inputs AFTER INSERT OR UPDATE OR DELETE ON saved_locations FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER default_location_inputs AFTER INSERT OR UPDATE OR DELETE ON default_starting_locations FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER bookmark_inputs AFTER INSERT OR UPDATE OR DELETE ON saved_places FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER override_inputs AFTER INSERT OR UPDATE OR DELETE ON starting_location_overrides FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER meetup_participant_inputs AFTER INSERT OR UPDATE OR DELETE ON meetup_participants FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER preference_inputs AFTER UPDATE ON meetup_preferences FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER preference_area_inputs AFTER INSERT OR UPDATE OR DELETE ON meetup_preference_governorates FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER preference_category_inputs AFTER INSERT OR UPDATE OR DELETE ON meetup_preference_categories FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER preference_budget_inputs AFTER INSERT OR UPDATE OR DELETE ON meetup_preference_budgets FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER participant_inputs AFTER INSERT OR UPDATE OR DELETE ON outing_participants FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER attendance_inputs AFTER INSERT OR UPDATE OR DELETE ON outing_attendance FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER outing_inputs AFTER UPDATE OF status,scheduled_at,ends_at,selected_place_id,location_latitude,location_longitude ON outings FOR EACH ROW EXECUTE FUNCTION v2_input_change();
CREATE TRIGGER departure_consent_inputs AFTER UPDATE OF departure_reminders,preparation_minutes ON user_notification_preferences FOR EACH ROW EXECUTE FUNCTION v2_input_change();

CREATE FUNCTION v2_preference_budget(place_level text) RETURNS text LANGUAGE sql IMMUTABLE STRICT AS $$
 SELECT CASE place_level WHEN 'free' THEN 'affordable' WHEN 'budget' THEN 'affordable' WHEN 'moderate' THEN 'moderate'
 WHEN 'expensive' THEN 'expensive' WHEN 'luxury' THEN 'expensive' END
$$;



CREATE FUNCTION v2_check_recommendation_tallies() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE rid uuid; bad boolean; calc uuid;
BEGIN
 IF TG_TABLE_NAME='meetup_calculations' THEN calc:=NEW.id;
 ELSIF TG_TABLE_NAME='meetup_recommendations' THEN rid:=NEW.id;
 ELSE rid:=CASE WHEN TG_OP='DELETE' THEN OLD.recommendation_id ELSE NEW.recommendation_id END; END IF;
 SELECT EXISTS (SELECT FROM meetup_recommendations r JOIN meetup_calculations c ON c.id=r.calculation_id
  LEFT JOIN LATERAL (SELECT count(*) n,sum(duration_seconds) duration,min(duration_seconds) shortest,max(duration_seconds) longest,
   avg(duration_seconds) mean,sum(distance_meters) distance FROM meetup_travel_estimates e WHERE e.recommendation_id=r.id AND route_status='available') t ON true
  WHERE c.status IN ('ready','partial') AND (c.id=calc OR r.id=rid) AND (t.n=0 OR t.duration<>r.total_duration_seconds
   OR t.shortest<>r.minimum_duration_seconds OR t.longest<>r.maximum_duration_seconds OR abs(t.mean-r.average_duration_seconds)>0.500001
   OR abs(t.distance-r.total_distance_meters)>0.500001)) INTO bad;
 IF bad THEN RAISE EXCEPTION 'Ready recommendation totals differ from available participant estimates' USING ERRCODE='23514'; END IF;
 RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER completed_recommendation_tallies AFTER UPDATE OF status ON meetup_calculations DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION v2_check_recommendation_tallies();
CREATE CONSTRAINT TRIGGER recommendation_tallies AFTER INSERT OR UPDATE ON meetup_recommendations DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION v2_check_recommendation_tallies();
CREATE CONSTRAINT TRIGGER estimate_tallies AFTER INSERT OR UPDATE OR DELETE ON meetup_travel_estimates DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION v2_check_recommendation_tallies();

CREATE FUNCTION v2_delivery_guard() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE prefs user_notification_preferences%ROWTYPE; account users%ROWTYPE; invitation group_invitations%ROWTYPE;
BEGIN
 IF NEW.status NOT IN ('processing','sent') THEN RETURN NEW; END IF;
 IF NEW.expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'Outbox item expired' USING ERRCODE='23514'; END IF;
 IF NEW.status='processing' AND NEW.lease_expires_at<=clock_timestamp() THEN RAISE EXCEPTION 'Outbox lease expired' USING ERRCODE='23514'; END IF;
 IF NEW.recipient_user_id IS NULL THEN RAISE EXCEPTION 'Delivery requires an identifiable authorized recipient' USING ERRCODE='23514'; END IF;
 SELECT * INTO STRICT account FROM users WHERE id=NEW.recipient_user_id FOR SHARE;
 SELECT * INTO STRICT prefs FROM user_notification_preferences WHERE user_id=NEW.recipient_user_id FOR SHARE;
 IF account.status<>'active' OR (NEW.channel='push' AND NOT prefs.push_enabled)
  OR (NEW.channel='whatsapp' AND (NOT prefs.whatsapp_enabled OR prefs.whatsapp_consent_at>clock_timestamp() OR NEW.recipient_phone IS DISTINCT FROM account.phone)) THEN
   RAISE EXCEPTION 'Delivery lacks channel consent or valid recipient' USING ERRCODE='23514'; END IF;
 IF NEW.group_invitation_id IS NOT NULL THEN
  SELECT * INTO STRICT invitation FROM group_invitations WHERE id=NEW.group_invitation_id FOR SHARE;
  IF NEW.event_type='group_invite' AND (invitation.status<>'pending' OR invitation.expires_at<=clock_timestamp() OR invitation.invited_phone<>account.phone OR NEW.group_id IS DISTINCT FROM invitation.group_id) THEN
   RAISE EXCEPTION 'Invitation recipient or state has changed' USING ERRCODE='23514'; END IF;
 ELSIF NEW.group_id IS NOT NULL AND NEW.event_type NOT IN ('invitation_resolved','member_left') AND NOT EXISTS
 (SELECT FROM group_members WHERE group_id=NEW.group_id AND user_id=account.id FOR SHARE) THEN
   RAISE EXCEPTION 'Group recipient no longer authorized' USING ERRCODE='23514'; END IF;
 IF NEW.outing_id IS NOT NULL AND NOT v2_can_participate(NEW.outing_id,account.id) AND (NEW.event_type<>'outing_invite' OR NOT EXISTS
  (SELECT FROM outing_participants WHERE outing_id=NEW.outing_id AND user_id=account.id AND participation_source='explicit_invitation' AND status='pending')) THEN
   RAISE EXCEPTION 'Outing recipient no longer authorized' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER delivery_gate BEFORE INSERT OR UPDATE OF status,lease_token,lease_expires_at,recipient_user_id,recipient_phone ON notification_events FOR EACH ROW EXECUTE FUNCTION v2_delivery_guard();
CREATE UNIQUE INDEX provider_message_delivery_once ON notification_delivery_logs(event_id,provider,provider_message_id,status) WHERE provider_message_id IS NOT NULL;
CREATE FUNCTION v2_restore_abandoned_leases() RETURNS bigint LANGUAGE sql AS $$
 WITH changed AS (
 UPDATE notification_events e SET status=CASE WHEN e.attempts>=e.max_attempts THEN 'dead' ELSE 'pending' END::notification_events_status,
  lease_token=NULL, lease_expires_at=NULL, next_attempt_at=statement_timestamp()
 WHERE id IN (SELECT id FROM notification_events WHERE status='processing' AND lease_expires_at<=statement_timestamp()
  ORDER BY lease_expires_at LIMIT 500 FOR UPDATE SKIP LOCKED) RETURNING 1) SELECT count(*) FROM changed
$$;
CREATE FUNCTION v2_check_departure_inputs() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE o outings%ROWTYPE; configured smallint;
BEGIN
 IF NEW.status NOT IN ('pending','processing','sent') THEN RETURN NEW; END IF;
 SELECT * INTO STRICT o FROM outings WHERE id=NEW.outing_id FOR SHARE;
 SELECT preparation_minutes INTO configured FROM user_notification_preferences WHERE user_id=NEW.user_id AND departure_reminders FOR SHARE;
 IF configured IS NULL OR configured<>NEW.preparation_minutes OR NEW.travel_input_version<>o.travel_input_version OR o.status<>'confirmed'
  OR o.scheduled_at IS NULL OR NEW.scheduled_send_at IS DISTINCT FROM o.scheduled_at-make_interval(secs=>NEW.duration_seconds,mins=>NEW.preparation_minutes)
  OR NOT EXISTS (SELECT FROM outing_attendance a WHERE a.outing_id=o.id AND a.user_id=NEW.user_id AND a.status='going')
  OR NOT EXISTS (SELECT FROM starting_location_overrides v WHERE v.outing_id=o.id AND v.user_id=NEW.user_id AND v.consent_policy_version='private-routing-v1'
    AND v.expires_at>statement_timestamp() AND (v.source_type<>'default_location' OR EXISTS (SELECT FROM default_starting_locations d WHERE d.user_id=v.user_id)))
 THEN RAISE EXCEPTION 'Reminder requires fresh authorized routing, schedule and RSVP' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER reminder_inputs BEFORE INSERT OR UPDATE ON departure_reminders FOR EACH ROW EXECUTE FUNCTION v2_check_departure_inputs();

-- Allocate revisions under a single row lock held to transaction end. Later revision
-- allocations wait for earlier commits (or rollback); sequence gaps are immaterial.
INSERT INTO catalog_state(catalog_key) VALUES('places');
CREATE FUNCTION v2_log_catalog(entity text, key text, op text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE gen uuid; rev bigint;
BEGIN
 IF key IS NULL THEN RETURN; END IF;
 UPDATE catalog_state SET revision=revision+1 WHERE catalog_key='places' RETURNING generation_id,revision INTO STRICT gen,rev;
 INSERT INTO catalog_changes(generation_id,revision,entity_type,entity_id,operation) VALUES(gen,rev,entity::catalog_changes_entity_type,key,op::catalog_changes_operation);
END $$;
CREATE FUNCTION v2_catalog_entry() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE entry jsonb; prior jsonb; key text; op text; gen uuid;
BEGIN
 entry:=CASE WHEN TG_OP='DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END;
 key:=entry->>TG_ARGV[1]; op:=CASE WHEN TG_OP='DELETE' AND TG_ARGV[2]='root' THEN 'delete' ELSE 'upsert' END;
 IF TG_OP='UPDATE' AND TG_ARGV[2]='child' THEN
  prior:=to_jsonb(OLD); IF (prior->>TG_ARGV[1]) IS DISTINCT FROM key THEN PERFORM v2_log_catalog(TG_ARGV[0],prior->>TG_ARGV[1],'upsert'); END IF;
 END IF;
 IF TG_TABLE_NAME='place_exception_intervals' THEN SELECT place_id::text INTO key FROM place_opening_exceptions WHERE id=key::uuid; END IF;
 -- Child events describe their parent. A cascade must never resurrect the deleted root.
 IF TG_ARGV[2]='child' AND TG_ARGV[0] IN ('place','rating','budget','opening_hours') AND NOT EXISTS(SELECT FROM places WHERE id=key::uuid) THEN RETURN NULL; END IF;
 PERFORM v2_log_catalog(TG_ARGV[0],key,op);
 RETURN NULL;
END $$;
CREATE TRIGGER catalog_country AFTER INSERT OR UPDATE OR DELETE ON countries FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('country','id','root');
CREATE TRIGGER catalog_governorate AFTER INSERT OR UPDATE OR DELETE ON governorates FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('governorate','id','root');
CREATE TRIGGER catalog_area AFTER INSERT OR UPDATE OR DELETE ON areas FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('area','id','root');
CREATE TRIGGER catalog_category_group AFTER INSERT OR UPDATE OR DELETE ON category_groups FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('category_group','id','root');
CREATE TRIGGER catalog_category AFTER INSERT OR UPDATE OR DELETE ON place_categories FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('category','id','root');
CREATE TRIGGER catalog_vibe AFTER INSERT OR UPDATE OR DELETE ON vibes FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('vibe','id','root');
CREATE TRIGGER catalog_brand AFTER INSERT OR UPDATE OR DELETE ON brands FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('brand','id','root');
CREATE TRIGGER catalog_market AFTER INSERT OR UPDATE OR DELETE ON brand_markets FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('brand','brand_id','child');
CREATE TRIGGER catalog_brand_asset AFTER INSERT OR UPDATE OR DELETE ON brand_assets FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('brand','brand_id','child');
CREATE TRIGGER catalog_venue AFTER INSERT OR UPDATE OR DELETE ON places FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('place','id','root');
CREATE TRIGGER catalog_image AFTER INSERT OR UPDATE OR DELETE ON place_images FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('image','id','root');
CREATE TRIGGER catalog_venue_vibe AFTER INSERT OR UPDATE OR DELETE ON place_vibes FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('place','place_id','child');
CREATE TRIGGER catalog_statistics AFTER INSERT OR UPDATE OR DELETE ON place_rating_statistics FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('rating','place_id','child');
CREATE TRIGGER catalog_prices AFTER INSERT OR UPDATE OR DELETE ON place_prices FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('budget','place_id','child');
CREATE TRIGGER catalog_budget AFTER INSERT OR UPDATE OR DELETE ON place_budgets FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('budget','place_id','child');
CREATE TRIGGER catalog_hours AFTER INSERT OR UPDATE OR DELETE ON place_opening_days FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('opening_hours','place_id','child');
CREATE TRIGGER catalog_intervals AFTER INSERT OR UPDATE OR DELETE ON place_opening_intervals FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('opening_hours','place_id','child');
CREATE TRIGGER catalog_exceptions AFTER INSERT OR UPDATE OR DELETE ON place_opening_exceptions FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('opening_hours','place_id','child');
CREATE TRIGGER catalog_exception_intervals AFTER INSERT OR UPDATE OR DELETE ON place_exception_intervals FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('opening_hours','exception_id','child');

CREATE FUNCTION v2_reset_catalog_generation() RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE gen uuid;
BEGIN
 UPDATE catalog_state SET generation_id=gen_random_uuid(),revision=0 WHERE catalog_key='places' RETURNING generation_id INTO STRICT gen;
 UPDATE meetup_sessions SET input_version=input_version+1,input_fingerprint=NULL WHERE status='active';
 DELETE FROM catalog_changes WHERE generation_id<>gen;
 RETURN gen;
END $$;
CREATE FUNCTION v2_expire_private_inputs() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 DELETE FROM starting_location_overrides WHERE id IN (SELECT id FROM starting_location_overrides WHERE expires_at<=statement_timestamp() LIMIT 500 FOR UPDATE SKIP LOCKED);
 UPDATE meetup_participants SET manual_latitude=NULL,manual_longitude=NULL,location_status='expired'
 WHERE id IN (SELECT id FROM meetup_participants WHERE manual_latitude IS NOT NULL AND location_expires_at<=statement_timestamp() LIMIT 500 FOR UPDATE SKIP LOCKED);
 UPDATE meetup_calculations SET shared_area=NULL,status='stale' WHERE id IN (SELECT id FROM meetup_calculations
 WHERE expires_at<=statement_timestamp() AND status<>'stale' LIMIT 500 FOR UPDATE SKIP LOCKED);
 DELETE FROM meetup_travel_estimates e USING meetup_recommendations r,meetup_calculations c
 WHERE e.recommendation_id=r.id AND r.calculation_id=c.id AND c.status='stale';
END $$;
REVOKE ALL ON FUNCTION v2_reset_catalog_generation(), v2_log_catalog(text,text,text), v2_expire_private_inputs(), v2_restore_abandoned_leases(),v2_rating_delta(uuid,smallint,boolean,integer) FROM PUBLIC;



-- Close eligibility and random selection mirror the existing creator-only tie flow.
CREATE FUNCTION v2_tied_options(outing uuid, n integer) RETURNS SETOF uuid LANGUAGE sql STABLE AS $$
 WITH scores AS (SELECT o.option_id,count(v.user_id) AS score FROM outing_voting_round_options o
 LEFT JOIN outing_votes v USING (outing_id,round_number,option_id) WHERE o.outing_id=outing AND o.round_number=n GROUP BY o.option_id)
 SELECT option_id FROM scores WHERE score=(SELECT max(score) FROM scores)
$$;
CREATE FUNCTION v2_resolve_tie(outing uuid, creator text, expected_round integer, next_deadline timestamptz DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE o outings%ROWTYPE; winner outing_vote_options%ROWTYPE; leaders uuid[]; r outing_voting_rounds%ROWTYPE;
BEGIN
 SELECT * INTO STRICT o FROM outings WHERE id=outing FOR UPDATE;
 IF o.created_by<>creator OR NOT v2_can_participate(outing,creator) THEN RAISE EXCEPTION 'Outing creator required' USING ERRCODE='42501'; END IF;
 IF next_deadline IS NOT NULL AND o.current_round_number=expected_round+1 AND o.status='voting' THEN RETURN NULL; END IF;
 IF o.current_round_number IS DISTINCT FROM expected_round THEN RAISE EXCEPTION 'Round changed' USING ERRCODE='23514'; END IF;
 IF o.status='confirmed' AND o.resolution_method='random_tie_break' THEN RETURN o.winning_option_id; END IF;
 SELECT * INTO STRICT r FROM outing_voting_rounds WHERE outing_id=o.id AND round_number=expected_round FOR UPDATE;
 IF o.status<>'voting' OR r.status<>'closed' OR r.close_reason NOT IN ('tie','zero_votes') OR coalesce(o.ends_at,o.scheduled_at)<=clock_timestamp()
 THEN RAISE EXCEPTION 'Outing has no pending tie' USING ERRCODE='23514'; END IF;
 SELECT array_agg(option_id) INTO leaders FROM v2_tied_options(o.id,expected_round) AS candidates(option_id);
 IF coalesce(cardinality(leaders),0)<2 THEN RAISE EXCEPTION 'Two or more tied options required' USING ERRCODE='23514'; END IF;
 IF next_deadline IS NOT NULL THEN
  IF next_deadline<=clock_timestamp() OR next_deadline>=o.scheduled_at THEN RAISE EXCEPTION 'Invalid revote deadline' USING ERRCODE='23514'; END IF;
  INSERT INTO outing_voting_rounds(outing_id,round_number,status,starts_at,ends_at) VALUES(o.id,expected_round+1,'active',clock_timestamp(),next_deadline);
  INSERT INTO outing_voting_round_options(outing_id,round_number,option_id) SELECT o.id,expected_round+1,unnest(leaders);
  UPDATE outings SET current_round_number=expected_round+1 WHERE id=o.id;
  RETURN NULL;
 END IF;
 SELECT * INTO STRICT winner FROM outing_vote_options WHERE id=ANY(leaders) ORDER BY gen_random_uuid() LIMIT 1;
 UPDATE outings SET status='confirmed',winning_option_id=winner.id,resolved_at=clock_timestamp(),resolution_method='random_tie_break',
     selected_place_id=winner.place_id,location_name=winner.snapshot_name,location_address=winner.snapshot_address,
     location_area_name=winner.snapshot_area,location_category_id=winner.category_id,location_latitude=winner.latitude,
     location_longitude=winner.longitude,cover_media_id=winner.cover_media_id WHERE id=o.id;
 RETURN winner.id;
END $$;
CREATE FUNCTION v2_revote_candidate() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.round_number>1 AND NOT EXISTS (SELECT FROM outing_voting_rounds r WHERE r.outing_id=NEW.outing_id AND r.round_number=NEW.round_number-1
   AND r.status='closed' AND r.close_reason IN ('tie','zero_votes') AND NEW.option_id IN (SELECT v2_tied_options(r.outing_id,r.round_number))) THEN
   RAISE EXCEPTION 'Revote requires a tied option from previous round' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER revote_candidate BEFORE INSERT OR UPDATE ON outing_voting_round_options FOR EACH ROW EXECUTE FUNCTION v2_revote_candidate();

CREATE FUNCTION v2_protect_closed_ballot() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF EXISTS (SELECT FROM outings WHERE id=OLD.outing_id) AND EXISTS (SELECT FROM outing_participants WHERE outing_id=OLD.outing_id AND user_id=OLD.user_id)
 AND EXISTS (SELECT FROM outing_voting_round_options WHERE outing_id=OLD.outing_id AND round_number=OLD.round_number AND option_id=OLD.option_id)
 AND EXISTS (SELECT FROM outing_voting_rounds WHERE outing_id=OLD.outing_id AND round_number=OLD.round_number AND (status<>'active' OR ends_at<=clock_timestamp()) FOR SHARE) THEN
  RAISE EXCEPTION 'Closed ballots are immutable' USING ERRCODE='23514'; END IF;
 RETURN OLD;
END $$;
CREATE TRIGGER closed_ballot_delete BEFORE DELETE ON outing_votes FOR EACH ROW EXECUTE FUNCTION v2_protect_closed_ballot();
CREATE TRIGGER ballot_identity BEFORE UPDATE ON outing_votes FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('outing_id','round_number','option_id','user_id');

CREATE FUNCTION v2_invalidate_catalog_place(venue uuid) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 UPDATE meetup_sessions s SET input_version=input_version+1,input_fingerprint=NULL WHERE s.status='active' AND EXISTS (
 SELECT FROM meetup_calculations c WHERE c.meetup_session_id=s.id AND c.status<>'stale' AND (
 EXISTS(SELECT FROM meetup_calculation_candidates cc WHERE cc.calculation_id=c.id AND cc.place_id=venue)
 OR EXISTS (SELECT FROM meetup_recommendations r WHERE r.calculation_id=c.id AND r.place_id=venue)));
END $$;
CREATE FUNCTION v2_invalidate_venue_inputs() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE venue uuid; owner_id text;
BEGIN
 IF TG_TABLE_NAME='places' THEN venue:=OLD.id;
 ELSE venue:=CASE WHEN TG_OP='DELETE' THEN OLD.place_id ELSE NEW.place_id END; END IF;
 PERFORM v2_invalidate_catalog_place(venue);
 IF TG_TABLE_NAME='places' THEN
  FOR owner_id IN SELECT user_id FROM saved_places WHERE place_id=venue LOOP
   UPDATE meetup_sessions s SET input_version=input_version+1,input_fingerprint=NULL WHERE s.status='active' AND EXISTS
    (SELECT FROM meetup_participants p WHERE p.meetup_session_id=s.id AND p.user_id=owner_id);
   PERFORM v2_stale_reminders(owner_id,NULL);
  END LOOP;
 END IF;
 RETURN NULL;
END $$;
CREATE TRIGGER venue_routing_inputs BEFORE UPDATE OF latitude,longitude,publication_status,eligibility_status,operational_status,area_id,category_id OR DELETE ON places FOR EACH ROW EXECUTE FUNCTION v2_invalidate_venue_inputs();
CREATE TRIGGER rating_routing_inputs AFTER INSERT OR UPDATE OR DELETE ON place_rating_statistics FOR EACH ROW EXECUTE FUNCTION v2_invalidate_venue_inputs();
CREATE TRIGGER budget_routing_inputs AFTER INSERT OR UPDATE OR DELETE ON place_budgets FOR EACH ROW EXECUTE FUNCTION v2_invalidate_venue_inputs();
CREATE FUNCTION v2_suppression_changed() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE x place_suppressions%ROWTYPE; venue uuid; pass integer;
BEGIN
 FOR pass IN 1..2 LOOP
  IF pass=1 THEN IF TG_OP='INSERT' THEN CONTINUE; END IF; x:=OLD;
  ELSE IF TG_OP='DELETE' THEN CONTINUE; END IF; x:=NEW; END IF;
  IF NOT x.is_active THEN CONTINUE; END IF;
  FOR venue IN SELECT x.place_id WHERE x.place_id IS NOT NULL UNION SELECT s.place_id FROM place_sources s
    WHERE (s.source_id,s.object_type,s.external_id)=(x.source_id,x.object_type,x.external_id) LOOP
    PERFORM v2_log_catalog('place',venue::text,'upsert'); PERFORM v2_invalidate_catalog_place(venue);
  END LOOP;
 END LOOP;
 RETURN NULL;
END $$;
CREATE TRIGGER suppression_visibility AFTER INSERT OR UPDATE OR DELETE ON place_suppressions FOR EACH ROW EXECUTE FUNCTION v2_suppression_changed();
CREATE VIEW current_meetup_recommendations AS SELECT r.* FROM meetup_recommendations r
 JOIN current_meetup_calculations c ON c.id=r.calculation_id JOIN discoverable_places p ON p.id=r.place_id;
REVOKE ALL ON FUNCTION v2_close_voting(uuid), v2_resolve_tie(uuid,text,integer,timestamptz), v2_stale_reminders(text,uuid),v2_invalidate_catalog_place(uuid) FROM PUBLIC;



CREATE FUNCTION v2_guard_override_scope() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.meetup_session_id IS NOT NULL THEN
  IF NOT v2_session_access(NEW.meetup_session_id,NEW.user_id) THEN RAISE EXCEPTION 'Meetup override requires authorized participation' USING ERRCODE='23514'; END IF;
 ELSIF NOT v2_can_participate(NEW.outing_id,NEW.user_id) THEN
   RAISE EXCEPTION 'Outing override requires accepted participation' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER scoped_override_authorization BEFORE INSERT OR UPDATE ON starting_location_overrides FOR EACH ROW EXECUTE FUNCTION v2_guard_override_scope();
CREATE TRIGGER scoped_override_identity BEFORE UPDATE ON starting_location_overrides FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('user_id','outing_id','meetup_session_id');
CREATE TRIGGER personal_location_owner BEFORE UPDATE ON saved_locations FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('user_id');
CREATE TRIGGER roster_identity BEFORE UPDATE ON outing_participants FOR EACH ROW EXECUTE FUNCTION v2_immutable_columns('outing_id','user_id');
CREATE FUNCTION v2_bump_outing_version() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF (NEW.status,NEW.scheduled_at,NEW.ends_at,NEW.selected_place_id,NEW.location_latitude,NEW.location_longitude)
   IS DISTINCT FROM (OLD.status,OLD.scheduled_at,OLD.ends_at,OLD.selected_place_id,OLD.location_latitude,OLD.location_longitude) THEN
   NEW.travel_input_version:=OLD.travel_input_version+1;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER outing_route_version BEFORE UPDATE ON outings FOR EACH ROW EXECUTE FUNCTION v2_bump_outing_version();

-- Place imports are country-exclusive because different providers may identify
-- the same physical place. All candidates in the one-shot release load use a
-- single guarded transaction and become partial receipts together.
CREATE UNIQUE INDEX place_one_running_sync_per_country
 ON place_sync_runs(country_id) WHERE status='running';

-- Ranking policy V1 uses a prior weight of 20, matching the previous default.
-- External ratings retain their own scale, attribution and observation count.
CREATE VIEW place_review_ranking AS
WITH global_stats AS (
 SELECT sum(s.rating_sum) AS total,sum(s.rating_count) AS reviews
 FROM place_rating_statistics s JOIN discoverable_places p ON p.id=s.place_id
)
SELECT s.place_id,1 AS policy_version,s.rating_count,
 s.rating_sum::numeric / s.rating_count AS average_rating,
 (s.rating_sum + 20 * (g.total / NULLIF(g.reviews,0))) / (s.rating_count + 20::numeric) AS bayesian_rating
FROM place_rating_statistics s
JOIN discoverable_places p ON p.id=s.place_id
CROSS JOIN global_stats g
WHERE s.rating_count>0;
COMMIT;
