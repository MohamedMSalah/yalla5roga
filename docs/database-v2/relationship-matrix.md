# Database V2 relationship matrix

The columns on the left reference the columns on the right in the same order. Every relationship uses `ON UPDATE NO ACTION`. The group owner membership foreign key is initially deferred. The other foreign keys are immediate. PostgreSQL permits an absent optional composite reference when a nullable member is null. Additional checks enforce source selection and required pointers at their relevant lifecycle stages.


## Users and authentication

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `users` | `profile_media_id` | `media_assets` | `id` | No | RESTRICT |
| `users` | `default_country_id` | `countries` | `id` | No | SET NULL |
| `user_notification_preferences` | `user_id` | `users` | `id` | Yes | CASCADE |
| `user_fcm_tokens` | `user_id` | `users` | `id` | Yes | CASCADE |
| `password_recoveries` | `user_id` | `users` | `id` | Yes | CASCADE |
| `password_recovery_limits` | — | — | — | — | — |

## Geographical architecture

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `countries` | — | — | — | — | — |
| `governorates` | `country_id` | `countries` | `id` | Yes | RESTRICT |
| `areas` | `governorate_id` | `governorates` | `id` | Yes | RESTRICT |
| `governorate_aliases` | `governorate_id` | `governorates` | `id` | Yes | CASCADE |
| `area_aliases` | `area_id` | `areas` | `id` | Yes | CASCADE |
| `governorate_sources` | `governorate_id` | `governorates` | `id` | Yes | CASCADE |
| `area_sources` | `area_id` | `areas` | `id` | Yes | CASCADE |

## Place classification

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `category_groups` | — | — | — | — | — |
| `place_categories` | `category_group_id` | `category_groups` | `id` | Yes | RESTRICT |
| `vibes` | — | — | — | — | — |
| `place_vibes` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_vibes` | `vibe_id` | `vibes` | `id` | Yes | CASCADE |

## Brands and physical places

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `brands` | — | — | — | — | — |
| `brand_aliases` | `brand_id` | `brands` | `id` | Yes | CASCADE |
| `brand_sources` | `brand_id` | `brands` | `id` | Yes | CASCADE |
| `brand_markets` | `brand_id` | `brands` | `id` | Yes | CASCADE |
| `brand_markets` | `country_id` | `countries` | `id` | Yes | RESTRICT |
| `brand_category_defaults` | `brand_id` | `brands` | `id` | Yes | CASCADE |
| `brand_category_defaults` | `category_id` | `place_categories` | `id` | Yes | CASCADE |
| `places` | `area_id` | `areas` | `id` | Yes | RESTRICT |
| `places` | `brand_id` | `brands` | `id` | No | RESTRICT |
| `places` | `category_id` | `place_categories` | `id` | Yes | RESTRICT |

## Multi-source place import

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `data_sources` | — | — | — | — | — |
| `place_sources` | `source_id` | `data_sources` | `id` | Yes | RESTRICT |
| `place_sources` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_import_candidates` | `run_id` | `place_sync_runs` | `id` | Yes | CASCADE |
| `place_import_candidates` | `source_id` | `data_sources` | `id` | Yes | RESTRICT |
| `place_import_candidates` | `matched_place_id` | `places` | `id` | No | SET NULL |
| `place_import_candidates` | `matched_area_id` | `areas` | `id` | No | SET NULL |
| `place_sync_runs` | `source_id` | `data_sources` | `id` | Yes | RESTRICT |
| `place_sync_runs` | `country_id` | `countries` | `id` | Yes | RESTRICT |
| `place_sync_regions` | `run_id` | `place_sync_runs` | `id` | Yes | CASCADE |
| `place_sync_regions` | `governorate_id` | `governorates` | `id` | Yes | RESTRICT |
| `place_sync_logs` | `run_id` | `place_sync_runs` | `id` | Yes | CASCADE |
| `place_sync_locks` | — | — | — | — | — |
| `place_status_history` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_status_history` | `run_id` | `place_sync_runs` | `id` | No | SET NULL |

## Eligibility and suppression

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `place_eligibility_policies` | `country_id` | `countries` | `id` | Yes | RESTRICT |
| `place_suppressions` | `country_id` | `countries` | `id` | Yes | RESTRICT |
| `place_suppressions` | `source_id` | `data_sources` | `id` | No | RESTRICT |
| `place_suppressions` | `place_id` | `places` | `id` | No | RESTRICT |
| `place_suppressions` | `country_id, policy_version` | `place_eligibility_policies` | `country_id, version` | Yes | RESTRICT |
| `place_eligibility_history` | `place_id` | `places` | `id` | No | SET NULL |
| `place_eligibility_history` | `country_id` | `countries` | `id` | Yes | RESTRICT |
| `place_eligibility_history` | `country_id, policy_version` | `place_eligibility_policies` | `country_id, version` | Yes | RESTRICT |

## Media, place images and brand assets

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `media_assets` | `owner_user_id` | `users` | `id` | No | SET NULL |
| `media_provenance` | `media_asset_id` | `media_assets` | `id` | Yes | CASCADE |
| `place_images` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_images` | `media_asset_id` | `media_assets` | `id` | Yes | RESTRICT |
| `brand_assets` | `brand_id` | `brands` | `id` | Yes | CASCADE |
| `brand_assets` | `country_id` | `countries` | `id` | No | RESTRICT |
| `brand_assets` | `media_asset_id` | `media_assets` | `id` | Yes | RESTRICT |

## Prices and opening hours

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `place_budgets` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_prices` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_opening_days` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_opening_intervals` | `place_id, weekday` | `place_opening_days` | `place_id, weekday` | Yes | CASCADE |
| `place_opening_exceptions` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_exception_intervals` | `exception_id` | `place_opening_exceptions` | `id` | Yes | CASCADE |

## Ratings and reviews

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `place_reviews` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_reviews` | `user_id` | `users` | `id` | Yes | CASCADE |
| `place_rating_statistics` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_external_ratings` | `place_id` | `places` | `id` | Yes | CASCADE |
| `place_external_ratings` | `source_id` | `data_sources` | `id` | Yes | RESTRICT |
| `place_review_reports` | `review_id` | `place_reviews` | `id` | Yes | CASCADE |
| `place_review_reports` | `reporter_id` | `users` | `id` | Yes | CASCADE |
| `place_review_blocks` | `viewer_id` | `users` | `id` | Yes | CASCADE |
| `place_review_blocks` | `author_id` | `users` | `id` | Yes | CASCADE |

## Groups and invitations

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `groups` | `owner_id` | `users` | `id` | Yes | RESTRICT |
| `groups` | `profile_media_id` | `media_assets` | `id` | No | RESTRICT |
| `groups` | `id, owner_id` | `group_members` | `group_id, user_id` | Yes | NO ACTION |
| `group_members` | `group_id` | `groups` | `id` | Yes | CASCADE |
| `group_members` | `user_id` | `users` | `id` | Yes | CASCADE |
| `group_invitations` | `group_id` | `groups` | `id` | Yes | CASCADE |
| `group_invitations` | `invited_by_user_id` | `users` | `id` | Yes | RESTRICT |
| `group_invitations` | `invitee_user_id` | `users` | `id` | No | SET NULL |

## Outings and participants

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `outings` | `group_id` | `groups` | `id` | No | RESTRICT |
| `outings` | `created_by` | `users` | `id` | Yes | RESTRICT |
| `outings` | `selected_place_id` | `places` | `id` | No | SET NULL |
| `outings` | `location_category_id` | `place_categories` | `id` | No | SET NULL |
| `outings` | `cover_media_id` | `media_assets` | `id` | No | SET NULL |
| `outings` | `id, current_round_number` | `outing_voting_rounds` | `outing_id, round_number` | No | NO ACTION |
| `outings` | `id, current_round_number, winning_option_id` | `outing_voting_round_options` | `outing_id, round_number, option_id` | No | NO ACTION |
| `outing_participants` | `outing_id` | `outings` | `id` | Yes | CASCADE |
| `outing_participants` | `user_id` | `users` | `id` | Yes | CASCADE |
| `outing_participants` | `invited_by_user_id` | `users` | `id` | No | SET NULL |
| `outing_attendance` | `outing_id, user_id` | `outing_participants` | `outing_id, user_id` | Yes | CASCADE |
| `outing_arrivals` | `outing_id, user_id` | `outing_participants` | `outing_id, user_id` | Yes | CASCADE |
| `saved_outings` | `user_id` | `users` | `id` | Yes | CASCADE |
| `saved_outings` | `outing_id` | `outings` | `id` | Yes | CASCADE |

## Voting and tie resolution

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `outing_vote_options` | `outing_id` | `outings` | `id` | Yes | CASCADE |
| `outing_vote_options` | `place_id` | `places` | `id` | No | SET NULL |
| `outing_vote_options` | `category_id` | `place_categories` | `id` | No | SET NULL |
| `outing_vote_options` | `cover_media_id` | `media_assets` | `id` | No | SET NULL |
| `outing_voting_rounds` | `outing_id` | `outings` | `id` | Yes | CASCADE |
| `outing_voting_round_options` | `outing_id, round_number` | `outing_voting_rounds` | `outing_id, round_number` | Yes | CASCADE |
| `outing_voting_round_options` | `option_id, outing_id` | `outing_vote_options` | `id, outing_id` | Yes | CASCADE |
| `outing_votes` | `outing_id, user_id` | `outing_participants` | `outing_id, user_id` | Yes | CASCADE |
| `outing_votes` | `outing_id, round_number, option_id` | `outing_voting_round_options` | `outing_id, round_number, option_id` | Yes | CASCADE |

## Outing drafts

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `outing_drafts` | `user_id` | `users` | `id` | Yes | CASCADE |
| `outing_drafts` | `group_id` | `groups` | `id` | No | CASCADE |
| `outing_draft_guests` | `draft_id` | `outing_drafts` | `id` | Yes | CASCADE |
| `outing_draft_guests` | `user_id` | `users` | `id` | Yes | CASCADE |
| `outing_draft_places` | `draft_id` | `outing_drafts` | `id` | Yes | CASCADE |
| `outing_draft_places` | `place_id` | `places` | `id` | No | SET NULL |
| `outing_draft_places` | `category_id` | `place_categories` | `id` | No | SET NULL |

## Saved places and personal locations

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `saved_places` | `user_id` | `users` | `id` | Yes | CASCADE |
| `saved_places` | `place_id` | `places` | `id` | Yes | CASCADE |
| `saved_locations` | `user_id` | `users` | `id` | Yes | CASCADE |
| `saved_locations` | `place_id` | `places` | `id` | No | SET NULL |
| `default_starting_locations` | `user_id` | `users` | `id` | Yes | CASCADE |
| `default_starting_locations` | `user_id, saved_location_id` | `saved_locations` | `user_id, id` | No | CASCADE |
| `default_starting_locations` | `user_id, saved_place_id` | `saved_places` | `user_id, place_id` | No | CASCADE |
| `starting_location_overrides` | `user_id` | `users` | `id` | Yes | CASCADE |
| `starting_location_overrides` | `meetup_session_id` | `meetup_sessions` | `id` | No | CASCADE |
| `starting_location_overrides` | `outing_id` | `outings` | `id` | No | CASCADE |
| `starting_location_overrides` | `user_id, saved_location_id` | `saved_locations` | `user_id, id` | No | CASCADE |
| `starting_location_overrides` | `user_id, saved_place_id` | `saved_places` | `user_id, place_id` | No | CASCADE |

## Location privacy and consent

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `user_location_privacy` | `user_id` | `users` | `id` | Yes | CASCADE |
| `group_location_privacy_overrides` | `group_id, user_id` | `group_members` | `group_id, user_id` | Yes | CASCADE |

## Smart meetup sessions

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `meetup_sessions` | `group_id` | `groups` | `id` | No | CASCADE |
| `meetup_sessions` | `outing_id` | `outings` | `id` | No | CASCADE |
| `meetup_sessions` | `created_by_user_id` | `users` | `id` | Yes | RESTRICT |
| `meetup_participants` | `meetup_session_id` | `meetup_sessions` | `id` | Yes | CASCADE |
| `meetup_participants` | `user_id` | `users` | `id` | No | CASCADE |
| `meetup_location_requests` | `participant_id` | `meetup_participants` | `id` | Yes | CASCADE |
| `meetup_location_requests` | `requested_by` | `users` | `id` | Yes | CASCADE |
| `meetup_preferences` | `meetup_session_id` | `meetup_sessions` | `id` | Yes | CASCADE |
| `meetup_preferences` | `country_id` | `countries` | `id` | Yes | RESTRICT |
| `meetup_preference_governorates` | `meetup_session_id` | `meetup_preferences` | `meetup_session_id` | Yes | CASCADE |
| `meetup_preference_governorates` | `governorate_id` | `governorates` | `id` | Yes | CASCADE |
| `meetup_preference_categories` | `meetup_session_id` | `meetup_preferences` | `meetup_session_id` | Yes | CASCADE |
| `meetup_preference_categories` | `category_id` | `place_categories` | `id` | Yes | CASCADE |
| `meetup_preference_budgets` | `meetup_session_id` | `meetup_preferences` | `meetup_session_id` | Yes | CASCADE |

## Routing and recommendations

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `meetup_calculations` | `meetup_session_id` | `meetup_sessions` | `id` | Yes | CASCADE |
| `meetup_calculation_participants` | `calculation_id` | `meetup_calculations` | `id` | Yes | CASCADE |
| `meetup_calculation_participants` | `participant_id` | `meetup_participants` | `id` | Yes | CASCADE |
| `meetup_calculation_candidates` | `calculation_id` | `meetup_calculations` | `id` | Yes | CASCADE |
| `meetup_calculation_candidates` | `place_id` | `places` | `id` | Yes | CASCADE |
| `meetup_recommendations` | `calculation_id` | `meetup_calculations` | `id` | Yes | CASCADE |
| `meetup_recommendations` | `place_id` | `places` | `id` | Yes | CASCADE |
| `meetup_travel_estimates` | `recommendation_id` | `meetup_recommendations` | `id` | Yes | CASCADE |
| `meetup_travel_estimates` | `participant_id` | `meetup_participants` | `id` | Yes | CASCADE |

## Smart meetup discovery pagination

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `meetup_discovery_searches` | `meetup_session_id` | `meetup_sessions` | `id` | Yes | CASCADE |
| `meetup_discovery_searches` | `requester_id` | `users` | `id` | Yes | CASCADE |
| `meetup_discovery_batches` | `search_id` | `meetup_discovery_searches` | `id` | Yes | CASCADE |
| `meetup_discovery_batches` | `calculation_id` | `meetup_calculations` | `id` | No | CASCADE |
| `meetup_discovery_batches` | `search_id, previous_batch_id` | `meetup_discovery_batches` | `search_id, id` | No | NO ACTION |
| `meetup_discovery_results` | `search_id` | `meetup_discovery_searches` | `id` | Yes | CASCADE |
| `meetup_discovery_results` | `place_id` | `places` | `id` | Yes | CASCADE |
| `meetup_discovery_results` | `search_id, batch_id` | `meetup_discovery_batches` | `search_id, id` | Yes | CASCADE |
| `meetup_discovery_results` | `recommendation_id, place_id` | `meetup_recommendations` | `id, place_id` | Yes | CASCADE |

## Chat system

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `chat_messages` | `outing_id, sender_id` | `outing_participants` | `outing_id, user_id` | Yes | CASCADE |
| `chat_reads` | `outing_id, user_id` | `outing_participants` | `outing_id, user_id` | Yes | CASCADE |
| `chat_reads` | `outing_id, last_read_message_id` | `chat_messages` | `outing_id, id` | No | CASCADE |

## Notifications and departure reminders

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `notifications` | `user_id` | `users` | `id` | Yes | CASCADE |
| `notifications` | `group_id` | `groups` | `id` | No | SET NULL |
| `notifications` | `outing_id` | `outings` | `id` | No | SET NULL |
| `notification_events` | `recipient_user_id` | `users` | `id` | No | SET NULL |
| `notification_events` | `group_id` | `groups` | `id` | No | SET NULL |
| `notification_events` | `outing_id` | `outings` | `id` | No | SET NULL |
| `notification_events` | `group_invitation_id` | `group_invitations` | `id` | No | SET NULL |
| `notification_delivery_logs` | `event_id` | `notification_events` | `id` | Yes | CASCADE |
| `departure_reminders` | `notification_event_id` | `notification_events` | `id` | No | SET NULL |
| `departure_reminders` | `outing_id, user_id` | `outing_participants` | `outing_id, user_id` | Yes | CASCADE |

## Account deletion and cleanup

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `account_deletions` | — | — | — | — | — |
| `account_deletion_media` | `account_key` | `account_deletions` | `account_key` | Yes | CASCADE |

## Catalog and client synchronization

| Child | Local columns | Parent | Referenced columns | Parent required | On delete |
| --- | --- | --- | --- | --- | --- |
| `catalog_state` | — | — | — | — | — |
| `catalog_changes` | — | — | — | — | — |
