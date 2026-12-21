# Database V2 data dictionary

PostgreSQL owns the defaults and constraints below. UTC instants use `timestamptz(6)`. An update trigger replaces `updated_at` on every update. The baseline uses PostGIS SRID 4326 for boundaries and calculates the venue Point from longitude and latitude. The [relationship matrix](relationship-matrix.md) gives composite foreign keys in order.

The schema has 94 application tables. The generated Prisma client treats PostGIS geometry as unsupported. Database queries can use PostgreSQL spatial functions and indexes for these fields. Constraint and index names and conditional predicates are defined in the baseline SQL.

## users

Primary key `id`. The unique `phone` index reserves populated phones across statuses. The active status requires an E.164 phone. The deleted status requires a null phone and a scrubbed profile.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `VARCHAR(128)` | Yes | — |
| `name` | `VARCHAR(100)` | Yes | — |
| `phone` | `VARCHAR(16)` | Active accounts | — |
| `password_hash` | `VARCHAR(255)` | No | — |
| `profile_media_id` | `UUID` | No | — |
| `default_country_id` | `UUID` | No | — |
| `preferred_language` | `VARCHAR(35)` | Yes | `'en'` |
| `default_transport_mode` | `transportation_mode` | No | — |
| `status` | `users_status` | Yes | `active` |
| `deleted_at` | `TIMESTAMPTZ` | Deleted accounts | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## user_notification_preferences

Primary key `user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `push_enabled` | `BOOLEAN` | Yes | `true` |
| `group_notifications` | `BOOLEAN` | Yes | `true` |
| `outing_notifications` | `BOOLEAN` | Yes | `true` |
| `voting_notifications` | `BOOLEAN` | Yes | `true` |
| `chat_notifications` | `BOOLEAN` | Yes | `true` |
| `meetup_notifications` | `BOOLEAN` | Yes | `true` |
| `departure_reminders` | `BOOLEAN` | Yes | `false` |
| `preparation_minutes` | `SMALLINT` | Yes | `10` |
| `whatsapp_enabled` | `BOOLEAN` | Yes | `false` |
| `whatsapp_consent_at` | `TIMESTAMPTZ` | No | — |
| `whatsapp_policy_version` | `VARCHAR(64)` | No | — |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## user_fcm_tokens

Primary key `id`. Other unique keys `token`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `token` | `VARCHAR(512)` | Yes | — |
| `platform` | `user_fcm_tokens_platform` | Yes | — |
| `last_seen_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `invalidated_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `user_id`.

## password_recoveries

Primary key `request_hash`. Other unique keys `proof_hash`, `reset_hash`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `request_hash` | `CHAR(64)` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `password_version` | `CHAR(64)` | Yes | — |
| `proof_hash` | `CHAR(64)` | No | — |
| `reset_hash` | `CHAR(64)` | No | — |
| `expires_at` | `TIMESTAMPTZ` | Yes | — |
| `consumed_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `expires_at`, `user_id`.

## password_recovery_limits

Primary key `key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `key` | `CHAR(64)` | Yes | — |
| `attempts` | `INTEGER` | Yes | `0` |
| `expires_at` | `TIMESTAMPTZ` | Yes | — |

Indexes `expires_at`.

## countries

Primary key `id`. Other unique keys `iso2`, `iso3`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `iso2` | `CHAR(2)` | Yes | — |
| `iso3` | `CHAR(3)` | Yes | — |
| `name_en` | `VARCHAR(100)` | Yes | — |
| `name_ar` | `VARCHAR(100)` | Yes | — |
| `calling_code` | `VARCHAR(8)` | Yes | — |
| `default_currency` | `CHAR(3)` | Yes | — |
| `default_language` | `VARCHAR(35)` | Yes | — |
| `supported_languages` | `VARCHAR(35)[]` | Yes | — |
| `default_timezone` | `VARCHAR(100)` | Yes | — |
| `supported_timezones` | `VARCHAR(100)[]` | Yes | — |
| `flag_key` | `VARCHAR(100)` | No | — |
| `center_latitude` | `DOUBLE PRECISION` | Yes | — |
| `center_longitude` | `DOUBLE PRECISION` | Yes | — |
| `default_zoom` | `DOUBLE PRECISION` | Yes | — |
| `boundary` | `GEOMETRY(MultiPolygon,4326)` | No | — |
| `is_active` | `BOOLEAN` | Yes | `false` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `boundary (GiST)`.

## governorates

Primary key `id`. Other unique keys `country_id, normalized_name`, `country_id, administrative_code`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `country_id` | `UUID` | Yes | — |
| `name_en` | `VARCHAR(150)` | Yes | — |
| `name_ar` | `VARCHAR(150)` | Yes | — |
| `normalized_name` | `VARCHAR(200)` | Yes | — |
| `administrative_code` | `VARCHAR(64)` | No | — |
| `timezone` | `VARCHAR(100)` | No | — |
| `center_latitude` | `DOUBLE PRECISION` | No | — |
| `center_longitude` | `DOUBLE PRECISION` | No | — |
| `boundary` | `GEOMETRY(MultiPolygon,4326)` | No | — |
| `status` | `geography_status` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `country_id, status`, `boundary (GiST)`.

## areas

Primary key `id`. Other unique keys `governorate_id, normalized_name`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `governorate_id` | `UUID` | Yes | — |
| `name_en` | `VARCHAR(150)` | Yes | — |
| `name_ar` | `VARCHAR(150)` | Yes | — |
| `normalized_name` | `VARCHAR(200)` | Yes | — |
| `area_type` | `areas_area_type` | Yes | — |
| `center_latitude` | `DOUBLE PRECISION` | No | — |
| `center_longitude` | `DOUBLE PRECISION` | No | — |
| `boundary` | `GEOMETRY(MultiPolygon,4326)` | No | — |
| `confidence` | `DOUBLE PRECISION` | No | — |
| `status` | `geography_status` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `governorate_id, status`, `boundary (GiST)`.

## governorate_aliases

Primary key `governorate_id, locale, normalized_name`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `governorate_id` | `UUID` | Yes | — |
| `locale` | `VARCHAR(35)` | Yes | — |
| `name` | `VARCHAR(200)` | Yes | — |
| `normalized_name` | `VARCHAR(200)` | Yes | — |

## area_aliases

Primary key `area_id, locale, normalized_name`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `area_id` | `UUID` | Yes | — |
| `locale` | `VARCHAR(35)` | Yes | — |
| `name` | `VARCHAR(200)` | Yes | — |
| `normalized_name` | `VARCHAR(200)` | Yes | — |

## governorate_sources

Primary key `provider, object_type, external_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `governorate_id` | `UUID` | Yes | — |
| `provider` | `VARCHAR(64)` | Yes | — |
| `object_type` | `VARCHAR(64)` | Yes | — |
| `external_id` | `VARCHAR(160)` | Yes | — |
| `source_version` | `VARCHAR(160)` | No | — |
| `license` | `VARCHAR(128)` | Yes | — |
| `attribution` | `VARCHAR(1000)` | Yes | — |
| `evidence` | `JSONB` | Yes | `'{}'` |
| `last_synced_at` | `TIMESTAMPTZ` | Yes | — |

## area_sources

Primary key `provider, object_type, external_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `area_id` | `UUID` | Yes | — |
| `provider` | `VARCHAR(64)` | Yes | — |
| `object_type` | `VARCHAR(64)` | Yes | — |
| `external_id` | `VARCHAR(160)` | Yes | — |
| `source_version` | `VARCHAR(160)` | No | — |
| `license` | `VARCHAR(128)` | Yes | — |
| `attribution` | `VARCHAR(1000)` | Yes | — |
| `evidence` | `JSONB` | Yes | `'{}'` |
| `last_synced_at` | `TIMESTAMPTZ` | Yes | — |

## category_groups

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `VARCHAR(64)` | Yes | — |
| `name_en` | `VARCHAR(100)` | Yes | — |
| `name_ar` | `VARCHAR(100)` | Yes | — |
| `icon_key` | `VARCHAR(100)` | No | — |
| `sort_order` | `INTEGER` | Yes | `0` |
| `is_active` | `BOOLEAN` | Yes | `true` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_categories

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `VARCHAR(64)` | Yes | — |
| `category_group_id` | `VARCHAR(64)` | Yes | — |
| `name_en` | `VARCHAR(100)` | Yes | — |
| `name_ar` | `VARCHAR(100)` | Yes | — |
| `icon_key` | `VARCHAR(100)` | Yes | — |
| `map_pin_asset_key` | `VARCHAR(150)` | Yes | — |
| `sort_order` | `INTEGER` | Yes | `0` |
| `is_active` | `BOOLEAN` | Yes | `true` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## vibes

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `VARCHAR(64)` | Yes | — |
| `name_en` | `VARCHAR(100)` | Yes | — |
| `name_ar` | `VARCHAR(100)` | Yes | — |
| `icon_key` | `VARCHAR(100)` | No | — |
| `sort_order` | `INTEGER` | Yes | `0` |
| `is_active` | `BOOLEAN` | Yes | `true` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_vibes

Primary key `place_id, vibe_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `place_id` | `UUID` | Yes | — |
| `vibe_id` | `VARCHAR(64)` | Yes | — |
| `source` | `VARCHAR(64)` | Yes | — |
| `confidence` | `DOUBLE PRECISION` | No | — |
| `evidence` | `JSONB` | Yes | `'{}'` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## brands

Primary key `id`. Other unique keys `identity_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `name` | `VARCHAR(150)` | Yes | — |
| `name_en` | `VARCHAR(150)` | No | — |
| `name_ar` | `VARCHAR(150)` | No | — |
| `normalized_name` | `VARCHAR(200)` | Yes | — |
| `identity_key` | `VARCHAR(200)` | Yes | — |
| `description` | `TEXT` | No | — |
| `website` | `VARCHAR(2048)` | No | — |
| `verification_status` | `brand_verification_status` | Yes | — |
| `is_active` | `BOOLEAN` | Yes | `true` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## brand_aliases

Primary key `brand_id, locale, normalized_name`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `brand_id` | `UUID` | Yes | — |
| `locale` | `VARCHAR(35)` | Yes | — |
| `name` | `VARCHAR(150)` | Yes | — |
| `normalized_name` | `VARCHAR(200)` | Yes | — |

## brand_sources

Primary key `provider, object_type, external_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `brand_id` | `UUID` | Yes | — |
| `provider` | `VARCHAR(64)` | Yes | — |
| `object_type` | `VARCHAR(64)` | Yes | — |
| `external_id` | `VARCHAR(160)` | Yes | — |
| `verification_status` | `brand_verification_status` | Yes | — |
| `evidence` | `JSONB` | Yes | `'{}'` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## brand_markets

Primary key `brand_id, country_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `brand_id` | `UUID` | Yes | — |
| `country_id` | `UUID` | Yes | — |
| `name_en` | `VARCHAR(150)` | No | — |
| `name_ar` | `VARCHAR(150)` | No | — |
| `website` | `VARCHAR(2048)` | No | — |
| `description` | `TEXT` | No | — |
| `is_active` | `BOOLEAN` | Yes | `true` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## brand_category_defaults

Primary key `brand_id, category_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `brand_id` | `UUID` | Yes | — |
| `category_id` | `VARCHAR(64)` | Yes | — |
| `sort_order` | `INTEGER` | Yes | `0` |

## branches

One optional brand membership per canonical place. The place UUID remains the public destination identifier.

| Column | PostgreSQL type | Required | Default |
| --- | --- | --- | --- |
| `id` | UUID | Yes | `gen_random_uuid()` |
| `brand_id` | UUID | Yes | — |
| `place_id` | UUID | Yes | — |
| `created_at` | TIMESTAMPTZ(6) | Yes | `CURRENT_TIMESTAMP` |
| `updated_at` | TIMESTAMPTZ(6) | Yes | `CURRENT_TIMESTAMP` |

`id` is the primary key. `place_id` is unique and `brand_id` is indexed. Brand deletion is restricted while referenced. An allowed place deletion removes its dependent membership. Updates of either referenced UUID use `NO ACTION`. A trigger maintains `updated_at`.

## places

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `area_id` | `UUID` | Yes | — |
| `brand_id` | `UUID` | No | — |
| `category_id` | `VARCHAR(64)` | Yes | — |
| `name` | `VARCHAR(200)` | Yes | — |
| `name_en` | `VARCHAR(200)` | No | — |
| `name_ar` | `VARCHAR(200)` | No | — |
| `normalized_name` | `VARCHAR(250)` | Yes | — |
| `branch_name` | `VARCHAR(150)` | No | — |
| `description` | `TEXT` | No | — |
| `address` | `VARCHAR(1000)` | No | — |
| `normalized_address` | `VARCHAR(1000)` | No | — |
| `latitude` | `DOUBLE PRECISION` | Yes | — |
| `longitude` | `DOUBLE PRECISION` | Yes | — |
| `location` | `GEOMETRY(Point,4326)` | Yes | `ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)` |
| `phone` | `VARCHAR(100)` | No | — |
| `website` | `VARCHAR(2048)` | No | — |
| `timezone` | `VARCHAR(100)` | No | — |
| `operational_status` | `operational_status` | Yes | — |
| `publication_status` | `places_publication_status` | Yes | — |
| `eligibility_status` | `eligibility_status` | Yes | — |
| `eligibility_policy_version` | `INTEGER` | No | — |
| `geography_confidence` | `DOUBLE PRECISION` | No | — |
| `geography_verified_at` | `TIMESTAMPTZ` | No | — |
| `last_verified_at` | `TIMESTAMPTZ` | No | — |
| `featured` | `BOOLEAN` | Yes | `false` |
| `manually_managed` | `BOOLEAN` | Yes | `false` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `area_id, category_id`, `brand_id, area_id`, `normalized_name`, `publication_status, eligibility_status, operational_status`, `updated_at, id`, `location (GiST)`.

## data_sources

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `VARCHAR(64)` | Yes | — |
| `name` | `VARCHAR(150)` | Yes | — |
| `website` | `VARCHAR(2048)` | No | — |
| `default_license` | `VARCHAR(128)` | No | — |
| `attribution` | `VARCHAR(1000)` | No | — |
| `is_active` | `BOOLEAN` | Yes | `true` |
| `configuration` | `JSONB` | Yes | `'{}'` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_sources

Primary key `source_id, object_type, external_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `source_id` | `VARCHAR(64)` | Yes | — |
| `object_type` | `VARCHAR(64)` | Yes | — |
| `external_id` | `VARCHAR(160)` | Yes | — |
| `place_id` | `UUID` | Yes | — |
| `source_release` | `VARCHAR(160)` | No | — |
| `source_url` | `VARCHAR(2048)` | No | — |
| `license` | `VARCHAR(128)` | Yes | — |
| `attribution` | `VARCHAR(1000)` | Yes | — |
| `source_payload` | `JSONB` | Yes | — |
| `match_confidence` | `DOUBLE PRECISION` | No | — |
| `first_seen_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `last_seen_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `missing_count` | `INTEGER` | Yes | `0` |
| `last_absence_release` | `VARCHAR(160)` | No | — |
| `source_status` | `place_sources_source_status` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `place_id`, `source_id, last_seen_at`.

## place_import_candidates

Primary key `id`. Other unique keys `run_id, source_id, object_type, external_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `run_id` | `UUID` | Yes | — |
| `source_id` | `VARCHAR(64)` | Yes | — |
| `object_type` | `VARCHAR(64)` | Yes | — |
| `external_id` | `VARCHAR(160)` | Yes | — |
| `raw_payload` | `JSONB` | Yes | — |
| `matched_place_id` | `UUID` | No | — |
| `matched_area_id` | `UUID` | No | — |
| `match_confidence` | `DOUBLE PRECISION` | No | — |
| `status` | `place_import_candidates_status` | Yes | — |
| `reason` | `VARCHAR(500)` | No | — |
| `expires_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_sync_runs

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `source_id` | `VARCHAR(64)` | Yes | — |
| `country_id` | `UUID` | Yes | — |
| `source_release` | `VARCHAR(160)` | No | — |
| `status` | `place_sync_runs_status` | Yes | — |
| `started_at` | `TIMESTAMPTZ` | No | — |
| `completed_at` | `TIMESTAMPTZ` | No | — |
| `dry_run` | `BOOLEAN` | Yes | `false` |
| `coverage_complete` | `BOOLEAN` | Yes | `false` |
| `processed_count` | `INTEGER` | Yes | `0` |
| `imported_count` | `INTEGER` | Yes | `0` |
| `updated_count` | `INTEGER` | Yes | `0` |
| `skipped_count` | `INTEGER` | Yes | `0` |
| `closed_count` | `INTEGER` | Yes | `0` |
| `failed_count` | `INTEGER` | Yes | `0` |
| `coverage` | `JSONB` | Yes | `'{}'` |
| `error_summary` | `JSONB` | Yes | `'{}'` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_sync_regions

Primary key `run_id, governorate_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `run_id` | `UUID` | Yes | — |
| `governorate_id` | `UUID` | Yes | — |
| `status` | `place_sync_regions_status` | Yes | — |
| `processed_count` | `INTEGER` | Yes | `0` |
| `completed_at` | `TIMESTAMPTZ` | No | — |

## place_sync_logs

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `run_id` | `UUID` | Yes | — |
| `level` | `place_sync_logs_level` | Yes | — |
| `code` | `VARCHAR(64)` | Yes | — |
| `external_id` | `VARCHAR(160)` | No | — |
| `details` | `JSONB` | Yes | `'{}'` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_sync_locks

Primary key `lock_key`. Other unique keys `token`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `lock_key` | `VARCHAR(200)` | Yes | — |
| `token` | `UUID` | Yes | — |
| `expires_at` | `TIMESTAMPTZ` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_status_history

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `place_id` | `UUID` | Yes | — |
| `run_id` | `UUID` | No | — |
| `old_status` | `operational_status` | No | — |
| `new_status` | `operational_status` | Yes | — |
| `reason` | `VARCHAR(500)` | Yes | — |
| `evidence` | `JSONB` | Yes | `'{}'` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_eligibility_policies

Primary key `country_id, version`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `country_id` | `UUID` | Yes | — |
| `version` | `INTEGER` | Yes | — |
| `rules` | `JSONB` | Yes | — |
| `is_active` | `BOOLEAN` | Yes | `false` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_suppressions

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `country_id` | `UUID` | Yes | — |
| `source_id` | `VARCHAR(64)` | No | — |
| `object_type` | `VARCHAR(64)` | No | — |
| `external_id` | `VARCHAR(160)` | No | — |
| `place_id` | `UUID` | No | — |
| `physical_fingerprint` | `CHAR(64)` | No | — |
| `policy_version` | `INTEGER` | Yes | — |
| `reason` | `VARCHAR(500)` | Yes | — |
| `evidence` | `JSONB` | Yes | `'{}'` |
| `is_active` | `BOOLEAN` | Yes | `true` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_eligibility_history

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `place_id` | `UUID` | No | — |
| `country_id` | `UUID` | Yes | — |
| `policy_version` | `INTEGER` | Yes | — |
| `previous_status` | `eligibility_status` | No | — |
| `new_status` | `eligibility_status` | Yes | — |
| `reason` | `VARCHAR(500)` | Yes | — |
| `evidence` | `JSONB` | Yes | `'{}'` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## media_assets

Primary key `id`. Other unique keys `bucket, object_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `storage_type` | `media_assets_storage_type` | Yes | — |
| `owner_user_id` | `VARCHAR(128)` | No | — |
| `purpose` | `media_assets_purpose` | Yes | — |
| `bucket` | `VARCHAR(255)` | No | — |
| `object_key` | `VARCHAR(512)` | No | — |
| `external_url` | `VARCHAR(2048)` | No | — |
| `mime_type` | `VARCHAR(100)` | No | — |
| `file_size` | `BIGINT` | No | — |
| `width` | `INTEGER` | No | — |
| `height` | `INTEGER` | No | — |
| `content_hash` | `CHAR(64)` | No | — |
| `visibility` | `media_assets_visibility` | Yes | — |
| `status` | `media_assets_status` | Yes | — |
| `upload_expires_at` | `TIMESTAMPTZ` | No | — |
| `verified_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## media_provenance

Primary key `id`. Other unique keys `provider, provider_asset_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `media_asset_id` | `UUID` | Yes | — |
| `provider` | `VARCHAR(64)` | Yes | — |
| `provider_asset_id` | `VARCHAR(200)` | No | — |
| `source_url` | `VARCHAR(2048)` | Yes | — |
| `license` | `VARCHAR(128)` | No | — |
| `license_url` | `VARCHAR(2048)` | No | — |
| `attribution` | `VARCHAR(1000)` | No | — |
| `rights_status` | `media_provenance_rights_status` | Yes | — |
| `availability_status` | `media_provenance_availability_status` | Yes | — |
| `rights_evidence` | `JSONB` | Yes | `'{}'` |
| `checked_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_images

Primary key `id`. Other unique keys `place_id, media_asset_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `place_id` | `UUID` | Yes | — |
| `media_asset_id` | `UUID` | Yes | — |
| `image_role` | `place_images_image_role` | Yes | — |
| `caption_en` | `VARCHAR(300)` | No | — |
| `caption_ar` | `VARCHAR(300)` | No | — |
| `sort_order` | `INTEGER` | Yes | `0` |
| `identity_status` | `place_images_identity_status` | Yes | — |
| `identity_evidence` | `JSONB` | Yes | `'{}'` |
| `publication_status` | `place_images_publication_status` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## brand_assets

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `brand_id` | `UUID` | Yes | — |
| `country_id` | `UUID` | No | — |
| `locale` | `VARCHAR(35)` | No | — |
| `media_asset_id` | `UUID` | Yes | — |
| `asset_type` | `brand_assets_asset_type` | Yes | — |
| `identity_status` | `brand_assets_identity_status` | Yes | — |
| `is_active` | `BOOLEAN` | Yes | `false` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_budgets

Primary key `place_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `place_id` | `UUID` | Yes | — |
| `budget_level` | `place_budgets_budget_level` | Yes | — |
| `min_per_person` | `NUMERIC(12,2)` | No | — |
| `max_per_person` | `NUMERIC(12,2)` | No | — |
| `currency` | `CHAR(3)` | Yes | — |
| `source` | `VARCHAR(64)` | Yes | — |
| `evidence` | `JSONB` | Yes | `'{}'` |
| `verified_at` | `TIMESTAMPTZ` | No | — |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_prices

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `place_id` | `UUID` | Yes | — |
| `label` | `VARCHAR(150)` | Yes | — |
| `amount` | `NUMERIC(12,2)` | Yes | — |
| `currency` | `CHAR(3)` | Yes | — |
| `pricing_unit` | `place_prices_pricing_unit` | Yes | — |
| `source` | `VARCHAR(64)` | Yes | — |
| `evidence` | `JSONB` | Yes | `'{}'` |
| `verified_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_opening_days

Primary key `place_id, weekday`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `place_id` | `UUID` | Yes | — |
| `weekday` | `weekday` | Yes | — |
| `day_status` | `opening_day_status` | Yes | — |
| `source` | `VARCHAR(64)` | Yes | — |
| `verified_at` | `TIMESTAMPTZ` | No | — |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_opening_intervals

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `place_id` | `UUID` | Yes | — |
| `weekday` | `weekday` | Yes | — |
| `opens_at` | `TIME` | Yes | — |
| `closes_at` | `TIME` | Yes | — |
| `closes_next_day` | `BOOLEAN` | Yes | `false` |

## place_opening_exceptions

Primary key `id`. Other unique keys `place_id, local_date`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `place_id` | `UUID` | Yes | — |
| `local_date` | `DATE` | Yes | — |
| `day_status` | `opening_day_status` | Yes | — |
| `reason` | `VARCHAR(200)` | No | — |
| `source` | `VARCHAR(64)` | Yes | — |
| `verified_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_exception_intervals

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `exception_id` | `UUID` | Yes | — |
| `opens_at` | `TIME` | Yes | — |
| `closes_at` | `TIME` | Yes | — |
| `closes_next_day` | `BOOLEAN` | Yes | `false` |

## place_reviews

Primary key `id`. Other unique keys `place_id, user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `place_id` | `UUID` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `rating` | `SMALLINT` | Yes | — |
| `review_text` | `VARCHAR(2000)` | No | — |
| `moderation_status` | `place_reviews_moderation_status` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_rating_statistics

Primary key `place_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `place_id` | `UUID` | Yes | — |
| `rating_sum` | `BIGINT` | Yes | `0` |
| `rating_count` | `INTEGER` | Yes | `0` |
| `written_review_count` | `INTEGER` | Yes | `0` |
| `one_star_count` | `INTEGER` | Yes | `0` |
| `two_star_count` | `INTEGER` | Yes | `0` |
| `three_star_count` | `INTEGER` | Yes | `0` |
| `four_star_count` | `INTEGER` | Yes | `0` |
| `five_star_count` | `INTEGER` | Yes | `0` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_external_ratings

Primary key `place_id, source_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `place_id` | `UUID` | Yes | — |
| `source_id` | `VARCHAR(64)` | Yes | — |
| `average_rating` | `NUMERIC(4,2)` | Yes | — |
| `rating_scale` | `SMALLINT` | Yes | — |
| `rating_count` | `INTEGER` | Yes | — |
| `source_url` | `VARCHAR(2048)` | No | — |
| `license` | `VARCHAR(128)` | Yes | — |
| `attribution` | `VARCHAR(1000)` | Yes | — |
| `verified_at` | `TIMESTAMPTZ` | Yes | — |

## place_review_reports

Primary key `id`. Other unique keys `review_id, reporter_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `review_id` | `UUID` | Yes | — |
| `reporter_id` | `VARCHAR(128)` | Yes | — |
| `reason` | `place_review_reports_reason` | Yes | — |
| `details` | `VARCHAR(1000)` | No | — |
| `status` | `place_review_reports_status` | Yes | — |
| `resolved_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## place_review_blocks

Primary key `viewer_id, author_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `viewer_id` | `VARCHAR(128)` | Yes | — |
| `author_id` | `VARCHAR(128)` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## groups

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `owner_id` | `VARCHAR(128)` | Yes | — |
| `name` | `VARCHAR(100)` | Yes | — |
| `bio` | `VARCHAR(500)` | No | — |
| `profile_media_id` | `UUID` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## group_members

Primary key `group_id, user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `group_id` | `UUID` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `joined_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `user_id, group_id`.

## group_invitations

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `group_id` | `UUID` | Yes | — |
| `invited_by_user_id` | `VARCHAR(128)` | Yes | — |
| `invited_phone` | `VARCHAR(16)` | Yes | — |
| `invitee_user_id` | `VARCHAR(128)` | No | — |
| `status` | `group_invitations_status` | Yes | — |
| `expires_at` | `TIMESTAMPTZ` | Yes | — |
| `resolved_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `invited_phone, status`, `group_id, status`.

## outings

Primary key `id`. Other unique keys `created_by, create_request_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `group_id` | `UUID` | No | — |
| `created_by` | `VARCHAR(128)` | Yes | — |
| `title` | `VARCHAR(100)` | Yes | — |
| `outing_type` | `outing_type` | Yes | — |
| `occasion` | `outing_occasion` | Yes | — |
| `status` | `outings_status` | Yes | — |
| `scheduled_at` | `TIMESTAMPTZ` | No | — |
| `ends_at` | `TIMESTAMPTZ` | No | — |
| `selected_place_id` | `UUID` | No | — |
| `location_name` | `VARCHAR(200)` | No | — |
| `location_address` | `VARCHAR(1000)` | No | — |
| `location_area_name` | `VARCHAR(150)` | No | — |
| `location_category_id` | `VARCHAR(64)` | No | — |
| `location_latitude` | `DOUBLE PRECISION` | No | — |
| `location_longitude` | `DOUBLE PRECISION` | No | — |
| `cover_media_id` | `UUID` | No | — |
| `current_round_number` | `INTEGER` | No | — |
| `winning_option_id` | `UUID` | No | — |
| `resolution_method` | `outings_resolution_method` | No | — |
| `resolved_at` | `TIMESTAMPTZ` | No | — |
| `cancelled_at` | `TIMESTAMPTZ` | No | — |
| `travel_input_version` | `INTEGER` | Yes | `1` |
| `create_request_key` | `VARCHAR(128)` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `group_id, status, scheduled_at`, `created_by, created_at`.

## outing_participants

Primary key `outing_id, user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `outing_id` | `UUID` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `participation_source` | `outing_participants_participation_source` | Yes | — |
| `invited_by_user_id` | `VARCHAR(128)` | No | — |
| `status` | `outing_participants_status` | Yes | — |
| `invited_at` | `TIMESTAMPTZ` | No | — |
| `accepted_at` | `TIMESTAMPTZ` | No | — |
| `expires_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `user_id, status`.

## outing_attendance

Primary key `outing_id, user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `outing_id` | `UUID` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `status` | `outing_attendance_status` | Yes | — |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## outing_arrivals

Primary key `outing_id, user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `outing_id` | `UUID` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `verification_method` | `outing_arrivals_verification_method` | Yes | — |
| `verification_distance` | `DOUBLE PRECISION` | No | — |
| `location_accuracy` | `DOUBLE PRECISION` | No | — |
| `arrived_at` | `TIMESTAMPTZ` | Yes | — |

## saved_outings

Primary key `user_id, outing_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `outing_id` | `UUID` | Yes | — |
| `saved_at` | `TIMESTAMPTZ` | Yes | `now()` |

## outing_vote_options

Primary key `id`. Other unique keys `id, outing_id`, `outing_id, place_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `outing_id` | `UUID` | Yes | — |
| `place_id` | `UUID` | No | — |
| `snapshot_name` | `VARCHAR(200)` | Yes | — |
| `snapshot_area` | `VARCHAR(150)` | No | — |
| `snapshot_address` | `VARCHAR(1000)` | No | — |
| `category_id` | `VARCHAR(64)` | No | — |
| `latitude` | `DOUBLE PRECISION` | No | — |
| `longitude` | `DOUBLE PRECISION` | No | — |
| `cover_media_id` | `UUID` | No | — |
| `sort_order` | `INTEGER` | Yes | `0` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## outing_voting_rounds

Primary key `outing_id, round_number`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `outing_id` | `UUID` | Yes | — |
| `round_number` | `INTEGER` | Yes | — |
| `status` | `outing_voting_rounds_status` | Yes | — |
| `starts_at` | `TIMESTAMPTZ` | Yes | — |
| `ends_at` | `TIMESTAMPTZ` | Yes | — |
| `closed_at` | `TIMESTAMPTZ` | No | — |
| `close_reason` | `outing_voting_rounds_close_reason` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## outing_voting_round_options

Primary key `outing_id, round_number, option_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `outing_id` | `UUID` | Yes | — |
| `round_number` | `INTEGER` | Yes | — |
| `option_id` | `UUID` | Yes | — |

## outing_votes

Primary key `outing_id, round_number, option_id, user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `outing_id` | `UUID` | Yes | — |
| `round_number` | `INTEGER` | Yes | — |
| `option_id` | `UUID` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## outing_drafts

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `group_id` | `UUID` | No | — |
| `title` | `VARCHAR(100)` | No | — |
| `outing_type` | `outing_type` | Yes | — |
| `occasion` | `outing_occasion` | Yes | — |
| `scheduled_at` | `TIMESTAMPTZ` | No | — |
| `ends_at` | `TIMESTAMPTZ` | No | — |
| `voting_enabled` | `BOOLEAN` | Yes | `false` |
| `vote_deadline` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## outing_draft_guests

Primary key `draft_id, user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `draft_id` | `UUID` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |

## outing_draft_places

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `draft_id` | `UUID` | Yes | — |
| `place_id` | `UUID` | No | — |
| `location_name` | `VARCHAR(200)` | Yes | — |
| `location_address` | `VARCHAR(1000)` | No | — |
| `category_id` | `VARCHAR(64)` | No | — |
| `latitude` | `DOUBLE PRECISION` | No | — |
| `longitude` | `DOUBLE PRECISION` | No | — |
| `sort_order` | `INTEGER` | Yes | `0` |

## saved_places

Primary key `user_id, place_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `place_id` | `UUID` | Yes | — |
| `preferred_transport_mode` | `transportation_mode` | No | — |
| `saved_at` | `TIMESTAMPTZ` | Yes | `now()` |

## saved_locations

Primary key `id`. Other unique keys `user_id, id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `name` | `VARCHAR(100)` | Yes | — |
| `location_type` | `saved_locations_location_type` | Yes | — |
| `place_id` | `UUID` | No | — |
| `latitude` | `DOUBLE PRECISION` | Yes | — |
| `longitude` | `DOUBLE PRECISION` | Yes | — |
| `approximate_area` | `VARCHAR(150)` | No | — |
| `address` | `VARCHAR(1000)` | No | — |
| `preferred_transport_mode` | `transportation_mode` | No | — |
| `last_client_edit_id` | `UUID` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## default_starting_locations

Primary key `user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `saved_location_id` | `UUID` | No | — |
| `saved_place_id` | `UUID` | No | — |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## starting_location_overrides

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `meetup_session_id` | `UUID` | No | — |
| `outing_id` | `UUID` | No | — |
| `source_type` | `starting_location_overrides_source_type` | Yes | — |
| `saved_location_id` | `UUID` | No | — |
| `saved_place_id` | `UUID` | No | — |
| `latitude` | `DOUBLE PRECISION` | No | — |
| `longitude` | `DOUBLE PRECISION` | No | — |
| `transport_mode` | `transportation_mode` | No | — |
| `consent_policy_version` | `VARCHAR(64)` | No | — |
| `expires_at` | `TIMESTAMPTZ` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## user_location_privacy

Primary key `user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `default_visibility` | `location_visibility` | Yes | `approximate` |
| `automatic_routing_usage` | `BOOLEAN` | Yes | `false` |
| `consent_at` | `TIMESTAMPTZ` | No | — |
| `consent_policy_version` | `VARCHAR(64)` | No | — |
| `authorization_revision` | `UUID` | Yes | `gen_random_uuid()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## group_location_privacy_overrides

Primary key `user_id, group_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `group_id` | `UUID` | Yes | — |
| `visibility_override` | `location_visibility` | No | Inherits account visibility |
| `routing_usage_override` | `BOOLEAN` | No | — |
| `consent_at` | `TIMESTAMPTZ` | No | — |
| `policy_version` | `VARCHAR(64)` | No | — |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## meetup_sessions

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `session_type` | `meetup_sessions_session_type` | Yes | — |
| `group_id` | `UUID` | No | — |
| `outing_id` | `UUID` | No | — |
| `created_by_user_id` | `VARCHAR(128)` | Yes | — |
| `status` | `meetup_sessions_status` | Yes | — |
| `input_version` | `INTEGER` | Yes | `1` |
| `input_fingerprint` | `CHAR(64)` | No | — |
| `expires_at` | `TIMESTAMPTZ` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `group_id, status`, `expires_at`.

## meetup_participants

Primary key `id`. Other unique keys `meetup_session_id, user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `meetup_session_id` | `UUID` | Yes | — |
| `participant_type` | `meetup_participants_participant_type` | Yes | — |
| `user_id` | `VARCHAR(128)` | No | — |
| `display_name` | `VARCHAR(100)` | No | — |
| `participation_status` | `meetup_participants_participation_status` | Yes | — |
| `location_status` | `meetup_participants_location_status` | Yes | — |
| `manual_latitude` | `DOUBLE PRECISION` | No | — |
| `manual_longitude` | `DOUBLE PRECISION` | No | — |
| `transport_mode` | `transportation_mode` | No | — |
| `location_expires_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## meetup_location_requests

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `participant_id` | `UUID` | Yes | — |
| `requested_by` | `VARCHAR(128)` | Yes | — |
| `status` | `meetup_location_requests_status` | Yes | — |
| `expires_at` | `TIMESTAMPTZ` | Yes | — |
| `responded_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## meetup_preferences

Primary key `meetup_session_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `meetup_session_id` | `UUID` | Yes | — |
| `country_id` | `UUID` | Yes | — |
| `optimization_mode` | `meetup_preferences_optimization_mode` | Yes | `balanced` |
| `minimum_rating` | `NUMERIC(2,1)` | No | — |
| `require_open_at_time` | `BOOLEAN` | Yes | `false` |
| `planned_meetup_at` | `TIMESTAMPTZ` | No | — |
| `prioritize_top_rated` | `BOOLEAN` | Yes | `false` |
| `prioritize_low_budget` | `BOOLEAN` | Yes | `false` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## meetup_preference_governorates

Primary key `meetup_session_id, governorate_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `meetup_session_id` | `UUID` | Yes | — |
| `governorate_id` | `UUID` | Yes | — |

## meetup_preference_categories

Primary key `meetup_session_id, category_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `meetup_session_id` | `UUID` | Yes | — |
| `category_id` | `VARCHAR(64)` | Yes | — |

## meetup_preference_budgets

Primary key `meetup_session_id, budget_level`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `meetup_session_id` | `UUID` | Yes | — |
| `budget_level` | `meetup_preference_budgets_budget_level` | Yes | — |

## meetup_calculations

Primary key `id`. Other unique keys `meetup_session_id, input_version, attempt`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `meetup_session_id` | `UUID` | Yes | — |
| `input_version` | `INTEGER` | Yes | — |
| `attempt` | `INTEGER` | Yes | — |
| `input_fingerprint` | `CHAR(64)` | Yes | — |
| `status` | `meetup_calculations_status` | Yes | — |
| `routing_engine` | `VARCHAR(32)` | Yes | `'valhalla'` |
| `routing_graph_version` | `VARCHAR(128)` | No | — |
| `optimization_policy_version` | `VARCHAR(64)` | Yes | — |
| `intended_participant_count` | `INTEGER` | Yes | — |
| `included_participant_count` | `INTEGER` | Yes | — |
| `unavailable_participant_count` | `INTEGER` | Yes | — |
| `candidate_count` | `INTEGER` | Yes | `0` |
| `expansion_iterations` | `INTEGER` | Yes | `0` |
| `shared_area` | `GEOMETRY(MultiPolygon,4326)` | No | — |
| `failure_code` | `VARCHAR(64)` | No | — |
| `started_at` | `TIMESTAMPTZ` | No | — |
| `completed_at` | `TIMESTAMPTZ` | No | — |
| `expires_at` | `TIMESTAMPTZ` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `status, expires_at`.

## meetup_calculation_participants

Primary key `calculation_id, participant_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `calculation_id` | `UUID` | Yes | — |
| `participant_id` | `UUID` | Yes | — |
| `transport_mode` | `transportation_mode` | Yes | — |
| `input_fingerprint` | `CHAR(64)` | Yes | — |
| `authorization_revision` | `UUID` | No | — |
| `routing_status` | `meetup_calculation_participants_routing_status` | Yes | — |

## meetup_calculation_candidates

Primary key `calculation_id, place_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `calculation_id` | `UUID` | Yes | — |
| `place_id` | `UUID` | Yes | — |
| `routing_status` | `meetup_calculation_candidates_routing_status` | Yes | — |
| `candidate_order` | `INTEGER` | Yes | — |

## meetup_recommendations

Primary key `id`. Other unique keys `calculation_id, place_id`, `calculation_id, rank`, `id, place_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `calculation_id` | `UUID` | Yes | — |
| `place_id` | `UUID` | Yes | — |
| `rank` | `INTEGER` | Yes | — |
| `average_duration_seconds` | `DOUBLE PRECISION` | Yes | — |
| `minimum_duration_seconds` | `INTEGER` | Yes | — |
| `maximum_duration_seconds` | `INTEGER` | Yes | — |
| `total_duration_seconds` | `BIGINT` | Yes | — |
| `total_distance_meters` | `DOUBLE PRECISION` | Yes | — |
| `duration_spread_seconds` | `INTEGER` | Yes | — |
| `fairness_score` | `DOUBLE PRECISION` | Yes | — |
| `match_score` | `DOUBLE PRECISION` | Yes | — |
| `bayesian_rating` | `DOUBLE PRECISION` | No | — |
| `ranking_details` | `JSONB` | No | — |
| `explanation_codes` | `VARCHAR(64)[]` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## meetup_travel_estimates

Primary key `recommendation_id, participant_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `recommendation_id` | `UUID` | Yes | — |
| `participant_id` | `UUID` | Yes | — |
| `transport_mode` | `transportation_mode` | Yes | — |
| `route_status` | `meetup_travel_estimates_route_status` | Yes | — |
| `duration_seconds` | `INTEGER` | No | — |
| `distance_meters` | `DOUBLE PRECISION` | No | — |

## meetup_discovery_searches

Primary key `id`. Other unique keys `meetup_session_id, requester_id, request_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `meetup_session_id` | `UUID` | Yes | — |
| `requester_id` | `VARCHAR(128)` | Yes | — |
| `request_key` | `VARCHAR(128)` | Yes | — |
| `input_version` | `INTEGER` | Yes | — |
| `configuration_fingerprint` | `CHAR(64)` | Yes | — |
| `random_seed` | `UUID` | Yes | — |
| `scan_cursor` | `UUID` | No | — |
| `configuration_snapshot` | `JSONB` | Yes | — |
| `status` | `meetup_discovery_searches_status` | Yes | — |
| `expires_at` | `TIMESTAMPTZ` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `status, expires_at`.

## meetup_discovery_batches

Primary key `id`. Other unique keys `search_id, sequence`, `search_id, request_key`, `search_id, id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `search_id` | `UUID` | Yes | — |
| `calculation_id` | `UUID` | No | — |
| `previous_batch_id` | `UUID` | No | — |
| `request_key` | `VARCHAR(128)` | Yes | — |
| `sequence` | `INTEGER` | Yes | — |
| `status` | `meetup_discovery_batches_status` | Yes | — |
| `stage` | `VARCHAR(64)` | No | — |
| `candidate_count` | `INTEGER` | Yes | `0` |
| `routed_count` | `INTEGER` | Yes | `0` |
| `lease_token` | `UUID` | No | — |
| `lease_expires_at` | `TIMESTAMPTZ` | No | — |
| `finished_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `status, lease_expires_at`.

## meetup_discovery_results

Primary key `search_id, place_id`. Other unique keys `search_id, position`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `search_id` | `UUID` | Yes | — |
| `batch_id` | `UUID` | Yes | — |
| `place_id` | `UUID` | Yes | — |
| `recommendation_id` | `UUID` | Yes | — |
| `position` | `INTEGER` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## chat_messages

Primary key `id`. Other unique keys `outing_id, sender_id, client_message_id`, `outing_id, id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `outing_id` | `UUID` | Yes | — |
| `sender_id` | `VARCHAR(128)` | Yes | — |
| `client_message_id` | `UUID` | Yes | — |
| `text` | `VARCHAR(2000)` | No | — |
| `sent_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `edited_at` | `TIMESTAMPTZ` | No | — |
| `deleted_at` | `TIMESTAMPTZ` | No | — |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `outing_id, sent_at DESC, id DESC`.

## chat_reads

Primary key `outing_id, user_id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `outing_id` | `UUID` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `last_read_message_id` | `UUID` | No | — |
| `last_read_at` | `TIMESTAMPTZ` | Yes | — |

## notifications

Primary key `id`. Other unique keys `event_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `type` | `VARCHAR(64)` | Yes | — |
| `title` | `VARCHAR(200)` | No | — |
| `body` | `VARCHAR(500)` | Yes | — |
| `group_id` | `UUID` | No | — |
| `outing_id` | `UUID` | No | — |
| `event_key` | `VARCHAR(191)` | Yes | — |
| `action_required` | `BOOLEAN` | Yes | `false` |
| `read_at` | `TIMESTAMPTZ` | No | — |
| `data` | `JSONB` | Yes | `'{}'` |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `user_id, created_at DESC`, `user_id, read_at`.

## notification_events

Primary key `id`. Other unique keys `event_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `event_key` | `VARCHAR(191)` | Yes | — |
| `event_type` | `VARCHAR(64)` | Yes | — |
| `channel` | `notification_events_channel` | Yes | — |
| `recipient_user_id` | `VARCHAR(128)` | No | — |
| `recipient_phone` | `VARCHAR(16)` | No | — |
| `group_id` | `UUID` | No | — |
| `outing_id` | `UUID` | No | — |
| `group_invitation_id` | `UUID` | No | — |
| `status` | `notification_events_status` | Yes | — |
| `payload` | `JSONB` | Yes | — |
| `attempts` | `SMALLINT` | Yes | `0` |
| `max_attempts` | `SMALLINT` | Yes | `5` |
| `next_attempt_at` | `TIMESTAMPTZ` | Yes | — |
| `lease_token` | `UUID` | No | — |
| `lease_expires_at` | `TIMESTAMPTZ` | No | — |
| `last_error` | `VARCHAR(1000)` | No | — |
| `sent_at` | `TIMESTAMPTZ` | No | — |
| `expires_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `status, next_attempt_at`, `recipient_user_id`, `status, lease_expires_at`.

## notification_delivery_logs

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `event_id` | `UUID` | Yes | — |
| `provider` | `VARCHAR(64)` | Yes | — |
| `provider_message_id` | `VARCHAR(160)` | No | — |
| `status` | `notification_delivery_logs_status` | Yes | — |
| `response` | `JSONB` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

## departure_reminders

Primary key `id`. Other unique keys `outing_id, user_id`, `deduplication_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `UUID` | Yes | `gen_random_uuid()` |
| `outing_id` | `UUID` | Yes | — |
| `user_id` | `VARCHAR(128)` | Yes | — |
| `transport_mode` | `transportation_mode` | Yes | — |
| `duration_seconds` | `INTEGER` | Yes | — |
| `preparation_minutes` | `SMALLINT` | Yes | — |
| `scheduled_send_at` | `TIMESTAMPTZ` | Yes | — |
| `travel_input_version` | `INTEGER` | Yes | — |
| `input_fingerprint` | `CHAR(64)` | Yes | — |
| `deduplication_key` | `CHAR(64)` | Yes | — |
| `status` | `departure_reminders_status` | Yes | — |
| `notification_event_id` | `UUID` | No | — |
| `sent_at` | `TIMESTAMPTZ` | No | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `status, scheduled_send_at`.

## account_deletions

Primary key `account_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `account_key` | `CHAR(64)` | Yes | — |
| `firebase_uid` | `VARCHAR(128)` | No | — |
| `user_id` | `VARCHAR(128)` | No | — |
| `status` | `account_deletions_status` | Yes | — |
| `requested_at` | `TIMESTAMPTZ` | Yes | — |
| `firebase_disabled_at` | `TIMESTAMPTZ` | No | — |
| `database_deleted_at` | `TIMESTAMPTZ` | No | — |
| `firebase_deleted_at` | `TIMESTAMPTZ` | No | — |
| `media_deleted_at` | `TIMESTAMPTZ` | No | — |
| `completed_at` | `TIMESTAMPTZ` | No | — |
| `retry_after` | `TIMESTAMPTZ` | No | — |
| `attempts` | `INTEGER` | Yes | `0` |
| `last_error_code` | `VARCHAR(64)` | No | — |

## account_deletion_media

Primary key `account_key, bucket, object_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `account_key` | `CHAR(64)` | Yes | — |
| `bucket` | `VARCHAR(255)` | Yes | — |
| `object_key` | `VARCHAR(512)` | Yes | — |
| `status` | `account_deletion_media_status` | Yes | — |
| `attempts` | `INTEGER` | Yes | `0` |
| `purge_after` | `TIMESTAMPTZ` | Yes | — |
| `deleted_at` | `TIMESTAMPTZ` | No | — |

## catalog_state

Primary key `catalog_key`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `catalog_key` | `VARCHAR(64)` | Yes | — |
| `generation_id` | `UUID` | Yes | `gen_random_uuid()` |
| `revision` | `BIGINT` | Yes | `0` |
| `updated_at` | `TIMESTAMPTZ` | Yes | `now()` |

## catalog_changes

Primary key `id`.

| Column | PostgreSQL type | Required | Database default or generation |
| --- | --- | --- | --- |
| `id` | `BIGINT` | Yes | `identity` |
| `generation_id` | `UUID` | Yes | — |
| `revision` | `BIGINT` | Yes | — |
| `entity_type` | `catalog_changes_entity_type` | Yes | — |
| `entity_id` | `VARCHAR(160)` | Yes | — |
| `operation` | `catalog_changes_operation` | Yes | — |
| `created_at` | `TIMESTAMPTZ` | Yes | `now()` |

Indexes `generation_id, revision, id`.

## Controlled values

| PostgreSQL enum | Values |
| --- | --- |
| `transportation_mode` | `CAR`, `MOTORCYCLE`, `METRO`, `WALKING`, `BICYCLE`, `MOTOR_SCOOTER`, `TAXI` |
| `users_status` | `active`, `disabled`, `deletion_pending`, `deleted` |
| `user_fcm_tokens_platform` | `android`, `ios`, `web` |
| `geography_status` | `pending`, `verified`, `inactive` |
| `areas_area_type` | `district`, `neighborhood`, `locality`, `settlement`, `other` |
| `brand_verification_status` | `unverified`, `verified`, `review` |
| `operational_status` | `unknown`, `open`, `temporarily_closed`, `permanently_closed` |
| `places_publication_status` | `draft`, `review`, `published`, `archived` |
| `eligibility_status` | `unknown`, `eligible`, `excluded`, `review_pending` |
| `place_sources_source_status` | `active`, `missing`, `retired` |
| `place_import_candidates_status` | `pending`, `matched`, `imported`, `rejected`, `review`, `failed` |
| `place_sync_runs_status` | `queued`, `running`, `completed`, `partial`, `failed`, `cancelled` |
| `place_sync_regions_status` | `pending`, `running`, `completed`, `partial`, `failed` |
| `place_sync_logs_level` | `info`, `warning`, `error` |
| `media_assets_storage_type` | `r2`, `external` |
| `media_assets_purpose` | `profile`, `group`, `outing`, `place_image`, `brand_logo`, `brand_cover`, `chat` |
| `media_assets_visibility` | `public`, `private` |
| `media_assets_status` | `pending`, `ready`, `failed`, `archived` |
| `media_provenance_rights_status` | `pending`, `approved`, `rejected` |
| `media_provenance_availability_status` | `unchecked`, `available`, `unavailable` |
| `place_images_image_role` | `cover`, `gallery` |
| `place_images_identity_status` | `pending`, `verified`, `rejected` |
| `place_images_publication_status` | `draft`, `published`, `archived` |
| `brand_assets_asset_type` | `logo`, `cover` |
| `brand_assets_identity_status` | `pending`, `verified`, `rejected` |
| `place_budgets_budget_level` | `free`, `budget`, `moderate`, `expensive`, `luxury` |
| `place_prices_pricing_unit` | `per_person`, `per_item`, `per_group`, `admission`, `other` |
| `weekday` | `monday`, `tuesday`, `wednesday`, `thursday`, `friday`, `saturday`, `sunday` |
| `opening_day_status` | `open`, `closed`, `unknown` |
| `place_reviews_moderation_status` | `visible`, `hidden` |
| `place_review_reports_reason` | `spam`, `harassment`, `inappropriate`, `off_topic`, `other` |
| `place_review_reports_status` | `open`, `dismissed`, `actioned` |
| `group_invitations_status` | `pending`, `accepted`, `declined`, `expired`, `revoked` |
| `outing_type` | `group`, `special_event` |
| `outing_occasion` | `none`, `birthday`, `wedding`, `celebration`, `other` |
| `outings_status` | `draft`, `voting`, `confirmed`, `cancelled`, `past` |
| `outings_resolution_method` | `direct`, `highest_votes`, `revote`, `random_tie_break`, `owner_decision` |
| `outing_participants_participation_source` | `creator`, `group_membership`, `explicit_invitation` |
| `outing_participants_status` | `pending`, `accepted`, `declined`, `expired`, `revoked` |
| `outing_attendance_status` | `going`, `maybe`, `not_going` |
| `outing_arrivals_verification_method` | `gps`, `approved_manual`, `legacy` |
| `outing_voting_rounds_status` | `active`, `closed`, `cancelled` |
| `outing_voting_rounds_close_reason` | `all_voted`, `deadline`, `unique_winner`, `tie`, `owner_confirmed`, `zero_votes`, `cancelled` |
| `saved_locations_location_type` | `home`, `work`, `university`, `gym`, `parents_house`, `custom` |
| `starting_location_overrides_source_type` | `default_location`, `personal_location`, `saved_place`, `manual_point` |
| `location_visibility` | `approximate`, `hidden`, `exact` |
| `meetup_sessions_session_type` | `group`, `standalone` |
| `meetup_sessions_status` | `active`, `completed`, `cancelled`, `expired` |
| `meetup_participants_participant_type` | `registered_user`, `manual` |
| `meetup_participants_participation_status` | `pending`, `accepted`, `declined`, `removed` |
| `meetup_participants_location_status` | `available`, `unavailable`, `consent_required`, `expired` |
| `meetup_location_requests_status` | `pending`, `accepted`, `declined`, `expired`, `cancelled` |
| `meetup_preferences_optimization_mode` | `balanced`, `equal_travel`, `fastest_overall`, `shortest_distance` |
| `meetup_preference_budgets_budget_level` | `affordable`, `moderate`, `expensive` |
| `meetup_calculations_status` | `queued`, `calculating`, `ready`, `partial`, `stale`, `failed`, `no_matching_venues`, `routing_unavailable`, `insufficient_data` |
| `meetup_calculation_participants_routing_status` | `included`, `unavailable`, `unsupported_mode`, `no_route`, `consent_missing` |
| `meetup_calculation_candidates_routing_status` | `pending`, `routed`, `partial`, `unreachable`, `excluded` |
| `meetup_travel_estimates_route_status` | `available`, `unavailable`, `unsupported_mode` |
| `meetup_discovery_searches_status` | `running`, `completed`, `partial`, `exhausted`, `failed`, `cancelled`, `superseded`, `expired`, `limit_reached` |
| `meetup_discovery_batches_status` | `queued`, `running`, `completed`, `partial`, `failed`, `cancelled` |
| `notification_events_channel` | `push`, `whatsapp`, `realtime` |
| `notification_events_status` | `pending`, `processing`, `sent`, `failed`, `dead`, `cancelled` |
| `notification_delivery_logs_status` | `sent`, `delivered`, `failed`, `rejected` |
| `departure_reminders_status` | `pending`, `processing`, `sent`, `cancelled`, `stale`, `failed`, `skipped` |
| `account_deletions_status` | `requested`, `processing`, `partial`, `completed`, `failed` |
| `account_deletion_media_status` | `pending`, `deleted`, `failed`, `retained_shared` |
| `catalog_changes_entity_type` | `country`, `governorate`, `area`, `category_group`, `category`, `vibe`, `brand`, `place`, `image`, `rating`, `budget`, `opening_hours` |
| `catalog_changes_operation` | `upsert`, `delete` |
