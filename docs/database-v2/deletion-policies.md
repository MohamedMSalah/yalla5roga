# Database V2 deletion policies

Every foreign key declares its deletion action. Account deletion requires the service to coordinate separately persisted identity cleanup, group ownership transfers and purgeable objects. Deletion preserves the original user row and its historical references. The account cleanup intent has a hashed key and a restricted reference to the retained user row. The media queue preserves object keys for external confirmation. Removing a database row never deletes a storage object.

Canonical country, geography, category and brand dependencies can block deletion. Venue-dependent bookmarks, prices, hours, and derived statistics follow their venue. Historical outing and vote-option snapshots can survive deletion of the selected venue. Transfer group ownership and adjust membership within the same transaction. The deferred owner-membership constraint validates the result at commit.

| Deletion action | Behavior |
| --- | --- |
| CASCADE | Remove dependent child rows. |
| RESTRICT | Reject a parent deletion while a referencing row exists. |
| NO ACTION | Require the relationship to hold when its constraint is checked. |
| SET NULL | Retain the child and clear its optional reference. |

## Users and authentication

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `media_assets` | `users` | `profile_media_id` | RESTRICT |
| `countries` | `users` | `default_country_id` | SET NULL |
| `users` | `user_notification_preferences` | `user_id` | CASCADE |
| `users` | `user_fcm_tokens` | `user_id` | CASCADE |
| `users` | `password_recoveries` | `user_id` | CASCADE |

## Geographical architecture

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `countries` | `governorates` | `country_id` | RESTRICT |
| `governorates` | `areas` | `governorate_id` | RESTRICT |
| `governorates` | `governorate_aliases` | `governorate_id` | CASCADE |
| `areas` | `area_aliases` | `area_id` | CASCADE |
| `governorates` | `governorate_sources` | `governorate_id` | CASCADE |
| `areas` | `area_sources` | `area_id` | CASCADE |

## Place classification

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `category_groups` | `place_categories` | `category_group_id` | RESTRICT |
| `places` | `place_vibes` | `place_id` | CASCADE |
| `vibes` | `place_vibes` | `vibe_id` | CASCADE |

## Brands and physical places

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `brands` | `brand_aliases` | `brand_id` | CASCADE |
| `brands` | `brand_sources` | `brand_id` | CASCADE |
| `brands` | `brand_markets` | `brand_id` | CASCADE |
| `countries` | `brand_markets` | `country_id` | RESTRICT |
| `brands` | `brand_category_defaults` | `brand_id` | CASCADE |
| `place_categories` | `brand_category_defaults` | `category_id` | CASCADE |
| `areas` | `places` | `area_id` | RESTRICT |
| `brands` | `places` | `brand_id` | RESTRICT |
| `place_categories` | `places` | `category_id` | RESTRICT |

## Multi-source place import

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `data_sources` | `place_sources` | `source_id` | RESTRICT |
| `places` | `place_sources` | `place_id` | CASCADE |
| `place_sync_runs` | `place_import_candidates` | `run_id` | CASCADE |
| `data_sources` | `place_import_candidates` | `source_id` | RESTRICT |
| `places` | `place_import_candidates` | `matched_place_id` | SET NULL |
| `areas` | `place_import_candidates` | `matched_area_id` | SET NULL |
| `data_sources` | `place_sync_runs` | `source_id` | RESTRICT |
| `countries` | `place_sync_runs` | `country_id` | RESTRICT |
| `place_sync_runs` | `place_sync_regions` | `run_id` | CASCADE |
| `governorates` | `place_sync_regions` | `governorate_id` | RESTRICT |
| `place_sync_runs` | `place_sync_logs` | `run_id` | CASCADE |
| `places` | `place_status_history` | `place_id` | CASCADE |
| `place_sync_runs` | `place_status_history` | `run_id` | SET NULL |

## Eligibility and suppression

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `countries` | `place_eligibility_policies` | `country_id` | RESTRICT |
| `countries` | `place_suppressions` | `country_id` | RESTRICT |
| `data_sources` | `place_suppressions` | `source_id` | RESTRICT |
| `places` | `place_suppressions` | `place_id` | RESTRICT |
| `place_eligibility_policies` | `place_suppressions` | `country_id, policy_version` | RESTRICT |
| `places` | `place_eligibility_history` | `place_id` | SET NULL |
| `countries` | `place_eligibility_history` | `country_id` | RESTRICT |
| `place_eligibility_policies` | `place_eligibility_history` | `country_id, policy_version` | RESTRICT |

## Media, place images and brand assets

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `users` | `media_assets` | `owner_user_id` | SET NULL |
| `media_assets` | `media_provenance` | `media_asset_id` | CASCADE |
| `places` | `place_images` | `place_id` | CASCADE |
| `media_assets` | `place_images` | `media_asset_id` | RESTRICT |
| `brands` | `brand_assets` | `brand_id` | CASCADE |
| `countries` | `brand_assets` | `country_id` | RESTRICT |
| `media_assets` | `brand_assets` | `media_asset_id` | RESTRICT |

## Prices and opening hours

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `places` | `place_budgets` | `place_id` | CASCADE |
| `places` | `place_prices` | `place_id` | CASCADE |
| `places` | `place_opening_days` | `place_id` | CASCADE |
| `place_opening_days` | `place_opening_intervals` | `place_id, weekday` | CASCADE |
| `places` | `place_opening_exceptions` | `place_id` | CASCADE |
| `place_opening_exceptions` | `place_exception_intervals` | `exception_id` | CASCADE |

## Ratings and reviews

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `places` | `place_reviews` | `place_id` | CASCADE |
| `users` | `place_reviews` | `user_id` | CASCADE |
| `places` | `place_rating_statistics` | `place_id` | CASCADE |
| `places` | `place_external_ratings` | `place_id` | CASCADE |
| `data_sources` | `place_external_ratings` | `source_id` | RESTRICT |
| `place_reviews` | `place_review_reports` | `review_id` | CASCADE |
| `users` | `place_review_reports` | `reporter_id` | CASCADE |
| `users` | `place_review_blocks` | `viewer_id` | CASCADE |
| `users` | `place_review_blocks` | `author_id` | CASCADE |

## Groups and invitations

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `users` | `groups` | `owner_id` | RESTRICT |
| `media_assets` | `groups` | `profile_media_id` | RESTRICT |
| `group_members` | `groups` | `id, owner_id` | NO ACTION |
| `groups` | `group_members` | `group_id` | CASCADE |
| `users` | `group_members` | `user_id` | CASCADE |
| `groups` | `group_invitations` | `group_id` | CASCADE |
| `users` | `group_invitations` | `invited_by_user_id` | RESTRICT |
| `users` | `group_invitations` | `invitee_user_id` | SET NULL |

## Outings and participants

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `groups` | `outings` | `group_id` | RESTRICT |
| `users` | `outings` | `created_by` | RESTRICT |
| `places` | `outings` | `selected_place_id` | SET NULL |
| `place_categories` | `outings` | `location_category_id` | SET NULL |
| `media_assets` | `outings` | `cover_media_id` | SET NULL |
| `outing_voting_rounds` | `outings` | `id, current_round_number` | NO ACTION |
| `outing_voting_round_options` | `outings` | `id, current_round_number, winning_option_id` | NO ACTION |
| `outings` | `outing_participants` | `outing_id` | CASCADE |
| `users` | `outing_participants` | `user_id` | CASCADE |
| `users` | `outing_participants` | `invited_by_user_id` | SET NULL |
| `outing_participants` | `outing_attendance` | `outing_id, user_id` | CASCADE |
| `outing_participants` | `outing_arrivals` | `outing_id, user_id` | CASCADE |
| `users` | `saved_outings` | `user_id` | CASCADE |
| `outings` | `saved_outings` | `outing_id` | CASCADE |

## Voting and tie resolution

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `outings` | `outing_vote_options` | `outing_id` | CASCADE |
| `places` | `outing_vote_options` | `place_id` | SET NULL |
| `place_categories` | `outing_vote_options` | `category_id` | SET NULL |
| `media_assets` | `outing_vote_options` | `cover_media_id` | SET NULL |
| `outings` | `outing_voting_rounds` | `outing_id` | CASCADE |
| `outing_voting_rounds` | `outing_voting_round_options` | `outing_id, round_number` | CASCADE |
| `outing_vote_options` | `outing_voting_round_options` | `option_id, outing_id` | CASCADE |
| `outing_participants` | `outing_votes` | `outing_id, user_id` | CASCADE |
| `outing_voting_round_options` | `outing_votes` | `outing_id, round_number, option_id` | CASCADE |

## Outing drafts

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `users` | `outing_drafts` | `user_id` | CASCADE |
| `groups` | `outing_drafts` | `group_id` | CASCADE |
| `outing_drafts` | `outing_draft_guests` | `draft_id` | CASCADE |
| `users` | `outing_draft_guests` | `user_id` | CASCADE |
| `outing_drafts` | `outing_draft_places` | `draft_id` | CASCADE |
| `places` | `outing_draft_places` | `place_id` | SET NULL |
| `place_categories` | `outing_draft_places` | `category_id` | SET NULL |

## Saved places and personal locations

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `users` | `saved_places` | `user_id` | CASCADE |
| `places` | `saved_places` | `place_id` | CASCADE |
| `users` | `saved_locations` | `user_id` | CASCADE |
| `places` | `saved_locations` | `place_id` | SET NULL |
| `users` | `default_starting_locations` | `user_id` | CASCADE |
| `saved_locations` | `default_starting_locations` | `user_id, saved_location_id` | CASCADE |
| `saved_places` | `default_starting_locations` | `user_id, saved_place_id` | CASCADE |
| `users` | `starting_location_overrides` | `user_id` | CASCADE |
| `meetup_sessions` | `starting_location_overrides` | `meetup_session_id` | CASCADE |
| `outings` | `starting_location_overrides` | `outing_id` | CASCADE |
| `saved_locations` | `starting_location_overrides` | `user_id, saved_location_id` | CASCADE |
| `saved_places` | `starting_location_overrides` | `user_id, saved_place_id` | CASCADE |

## Location privacy and consent

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `users` | `user_location_privacy` | `user_id` | CASCADE |
| `group_members` | `group_location_privacy_overrides` | `group_id, user_id` | CASCADE |

## Smart meetup sessions

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `groups` | `meetup_sessions` | `group_id` | CASCADE |
| `outings` | `meetup_sessions` | `outing_id` | CASCADE |
| `users` | `meetup_sessions` | `created_by_user_id` | RESTRICT |
| `meetup_sessions` | `meetup_participants` | `meetup_session_id` | CASCADE |
| `users` | `meetup_participants` | `user_id` | CASCADE |
| `meetup_participants` | `meetup_location_requests` | `participant_id` | CASCADE |
| `users` | `meetup_location_requests` | `requested_by` | CASCADE |
| `meetup_sessions` | `meetup_preferences` | `meetup_session_id` | CASCADE |
| `countries` | `meetup_preferences` | `country_id` | RESTRICT |
| `meetup_preferences` | `meetup_preference_governorates` | `meetup_session_id` | CASCADE |
| `governorates` | `meetup_preference_governorates` | `governorate_id` | CASCADE |
| `meetup_preferences` | `meetup_preference_categories` | `meetup_session_id` | CASCADE |
| `place_categories` | `meetup_preference_categories` | `category_id` | CASCADE |
| `meetup_preferences` | `meetup_preference_budgets` | `meetup_session_id` | CASCADE |

## Routing and recommendations

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `meetup_sessions` | `meetup_calculations` | `meetup_session_id` | CASCADE |
| `meetup_calculations` | `meetup_calculation_participants` | `calculation_id` | CASCADE |
| `meetup_participants` | `meetup_calculation_participants` | `participant_id` | CASCADE |
| `meetup_calculations` | `meetup_calculation_candidates` | `calculation_id` | CASCADE |
| `places` | `meetup_calculation_candidates` | `place_id` | CASCADE |
| `meetup_calculations` | `meetup_recommendations` | `calculation_id` | CASCADE |
| `places` | `meetup_recommendations` | `place_id` | CASCADE |
| `meetup_recommendations` | `meetup_travel_estimates` | `recommendation_id` | CASCADE |
| `meetup_participants` | `meetup_travel_estimates` | `participant_id` | CASCADE |

## Smart meetup discovery pagination

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `meetup_sessions` | `meetup_discovery_searches` | `meetup_session_id` | CASCADE |
| `users` | `meetup_discovery_searches` | `requester_id` | CASCADE |
| `meetup_discovery_searches` | `meetup_discovery_batches` | `search_id` | CASCADE |
| `meetup_calculations` | `meetup_discovery_batches` | `calculation_id` | CASCADE |
| `meetup_discovery_batches` | `meetup_discovery_batches` | `search_id, previous_batch_id` | NO ACTION |
| `meetup_discovery_searches` | `meetup_discovery_results` | `search_id` | CASCADE |
| `places` | `meetup_discovery_results` | `place_id` | CASCADE |
| `meetup_discovery_batches` | `meetup_discovery_results` | `search_id, batch_id` | CASCADE |
| `meetup_recommendations` | `meetup_discovery_results` | `recommendation_id, place_id` | CASCADE |

## Chat system

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `outing_participants` | `chat_messages` | `outing_id, sender_id` | CASCADE |
| `outing_participants` | `chat_reads` | `outing_id, user_id` | CASCADE |
| `chat_messages` | `chat_reads` | `outing_id, last_read_message_id` | CASCADE |

## Notifications and departure reminders

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `users` | `notifications` | `user_id` | CASCADE |
| `groups` | `notifications` | `group_id` | SET NULL |
| `outings` | `notifications` | `outing_id` | SET NULL |
| `users` | `notification_events` | `recipient_user_id` | SET NULL |
| `groups` | `notification_events` | `group_id` | SET NULL |
| `outings` | `notification_events` | `outing_id` | SET NULL |
| `group_invitations` | `notification_events` | `group_invitation_id` | SET NULL |
| `notification_events` | `notification_delivery_logs` | `event_id` | CASCADE |
| `notification_events` | `departure_reminders` | `notification_event_id` | SET NULL |
| `outing_participants` | `departure_reminders` | `outing_id, user_id` | CASCADE |

## Account deletion and cleanup

The account moves from active to deletion pending in the same transaction that erases private data, cancels affected outings, transfers eligible groups and records provider work. Pending accounts cannot authenticate. The unique index reserves the original phone until Firebase and R2 work are both complete. Finalization writes the terminal status and completion timestamp, and clears the phone in the same transaction. A check constraint requires terminal rows to hold only the scrubbed profile fields. The original ID and creation timestamp remain available for historical foreign keys.

Phone-linked invitations and pending invitations from the old account are erased. Historical invitations sent to other people can retain their anonymized sender reference. Closed ballot records, outings and chat identifiers survive. The service redacts chat from the departing sender and structured mentions of that sender. Personal RSVP and arrival data, inbox and outbox copies, meetup inputs and affected derived searches, and owned private objects follow the erasure journal. Commercial catalog assets with independent publication references stay attached to their public entities.

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
| `users` | `account_deletions` | `user_id` | RESTRICT |
| `account_deletions` | `account_deletion_media` | `account_key` | CASCADE |

## Catalog and client synchronization

| Parent | Referencing child | Foreign key columns | On delete |
| --- | --- | --- | --- |
