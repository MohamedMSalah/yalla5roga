# Legacy mapping and retention

The following map covers the previous active Prisma checkout and the additional objects found on the configured Neon source. It describes feature intent and schema replacement. Only account rows are read for restoration. Catalog data comes from pinned external observations.

| Legacy objects and fields | V2 destination |
| --- | --- |
| `users.id`, `name`, `phone`, `password_hash`, and audit timestamps | Preserve exact values. Use the known Firebase status and map `default_transportation_mode` to `default_transport_mode`. |
| `users.image_url`, JSON notification preferences, `user_fcm_tokens`, `password_recoveries`, `password_recovery_limits` | Nullable profile media. Initialize safe notification defaults. Renew tokens and recovery state through V2 application flows. |
| `account_deletions`, `account_deletion_media` | Retain the coordinated deletion framework. The source had no pending deletion or pending media cleanup. |
| Legacy `countries`, `geographical_entities`, `geographical_entity_aliases`, `geographical_entity_sources`, and `search_regions` | `countries`, `governorates`, `areas`, dedicated alias and provider links. Place geography has one canonical lineage through its area. |
| `places` duplicated region names, source identifiers/tags, legacy active/status flags and independent image/logo URLs | One physical venue with its own primary category, an area and optional brand. Typed publication, eligibility and operational state. Source payloads and media are separate. |
| `place_categories`, `vibes`, `place_vibes` and legacy `outing_vibe` | Stable category and vibe keys with dedicated category groups, map pin asset keys, relational vibe links and evidence. |
| `place_brands`, `place_brand_aliases`, `place_brand_identifiers`, `place_brand_markets`, `place_brand_assets`, `place_brand_category_defaults` | `brands`, `brand_aliases`, `brand_sources`, `brand_markets`, `brand_assets`, `brand_category_defaults`. |
| `place_source_records`, `place_sync_lock`, `place_sync_runs`, `place_sync_logs`, `place_status_changes` | `place_sources`, `place_sync_locks`, `place_sync_runs`, `place_sync_logs`, `place_status_history`, plus staging and run-region records. |
| `place_suppressions`, `place_eligibility_audit`, `place_eligibility_policies` | Fresh policies and source-based exclusion evidence. Optional canonical links and country-consistent `place_eligibility_history`. |
| `media_assets`, `place_images`, old profile and entity image references | Typed assets and provenance with explicit purpose, licensing, availability and identity requirements. |
| `place_prices`, `place_hours` | Provenanced prices and budgets, opening days and intervals, dated exceptions and exception intervals. |
| `place_reviews`, `place_review_reports`, `place_review_blocks`, `place_rating_statistics` | V2 moderation, composite user blocks, transactional counters and versioned Bayesian ranking. Independently sourced external ratings have separate storage. |
| `groups`, `group_members`, `group_invitations` and `group_role` | The single `groups.owner_id` is authoritative. Membership and invitations remain relational. |
| `outings`, `outing_guests`, `outing_attendance`, `outing_arrivals`, `saved_outings` | V2 outing lifecycle with immutable venue snapshots and explicit outing participants. Attendance and GPS arrival remain independent. |
| `outing_vote_options`, `outing_voting_rounds`, `outing_voting_round_options`, `outing_votes` | Outing-scoped round and option keys, creator-controlled tie resolution, idempotent multi-option ballots and an optional winner. |
| `outing_drafts` JSON guests/venues | `outing_draft_guests` and `outing_draft_places` with scoped relationships. |
| `saved_places`, `saved_locations`, `default_starting_locations`, `starting_location_overrides`, `user_location_privacy`, `user_location_group_exclusions` | Fresh tables with owner-scoped references, one override scope, one default point source and group privacy overrides. |
| `meetup_sessions`, `meetup_manual_participants`, `meetup_preferences`, `meetup_preference_search_regions`, `meetup_preference_categories`, legacy selection arrays | Joined registered or manual participants, scoped location requests and normalized governorate, category and budget preferences. |
| `meetup_calculations`, `meetup_recommendations`, `meetup_discovered_places`, `meetup_discovery_searches`, `meetup_discovery_batches`, `meetup_discovery_places` | Versioned calculations, participant and candidate links, per-participant estimates and one capped result relation. |
| `chat_messages`, `chat_reads` | Text messages, sender idempotency, scoped read pointers and deletion tombstones. |
| `notifications`, `notification_events`, `notification_delivery_logs`, `departure_reminder_preferences`, `departure_reminders` | User preferences, outbox, delivery history and outing-scoped reminders with verified current inputs. |
| `place_catalog_changes` and `_prisma_migrations` | A new catalog generation and commit-ordered revision log. New Prisma history has one V2 baseline. |

V2 and the source can coexist while the legacy application is live. The source object's presence in the legacy database does not add a compatibility dependency to V2. See the [dependency audit](application-impact-report.md) and [deletion policies](deletion-policies.md).
