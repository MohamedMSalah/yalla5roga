# Database V2 entity relationships

Each diagram shows a domain’s tables and their referenced parents. A circle marks an optional relationship and a crow’s foot allows multiple records. See the [database architecture](../DATABASE_ARCHITECTURE.md) for migration and deployment context, the [relationship matrix](relationship-matrix.md) for foreign key columns, and the [data dictionary](data-dictionary.md) for physical types.

Text-only chat has two tables. The current send-message handler accepts text and an optional client message UUID. The conditional attachment table is omitted. Catalog changes use a generation and revision pair and may describe deleted entities, so their entity identifiers have no foreign keys.

## Users and authentication

```mermaid
erDiagram
  media_assets |o--o{ users : "profile_media_id"
  countries |o--o{ users : "default_country_id"
  users ||--o| user_notification_preferences : "user_id"
  users ||--o{ user_fcm_tokens : "user_id"
  users ||--o{ password_recoveries : "user_id"
  password_recovery_limits {
    string key PK
  }
```

## Administrative geography and branches

Every place is a physical venue. Its required area leads to one governorate and one country. A place may also belong to a brand with a market in that country. The database enforces the market requirement through a trigger.

```mermaid
erDiagram
  countries {
    uuid id PK
  }
  countries ||--o{ governorates : "country_id"
  governorates ||--o{ areas : "governorate_id"
  areas ||--o{ places : "area_id"
  brands |o--o{ places : "brand_id"
  place_categories ||--o{ places : "category_id"
  governorates ||--o{ governorate_aliases : "governorate_id"
  areas ||--o{ area_aliases : "area_id"
  governorates ||--o{ governorate_sources : "governorate_id"
  areas ||--o{ area_sources : "area_id"
```

## Place classification

```mermaid
erDiagram
  category_groups {
    string id PK
  }
  category_groups ||--o{ place_categories : "category_group_id"
  vibes {
    string id PK
  }
  places ||--o{ place_vibes : "place_id"
  vibes ||--o{ place_vibes : "vibe_id"
```

## Brand metadata and markets

```mermaid
erDiagram
  brands {
    uuid id PK
  }
  brands ||--o{ brand_aliases : "brand_id"
  brands ||--o{ brand_sources : "brand_id"
  brands ||--o{ brand_markets : "brand_id"
  countries ||--o{ brand_markets : "country_id"
  brands ||--o{ brand_category_defaults : "brand_id"
  place_categories ||--o{ brand_category_defaults : "category_id"
```

## Multi-source place import

```mermaid
erDiagram
  data_sources {
    string id PK
  }
  data_sources ||--o{ place_sources : "source_id"
  places ||--o{ place_sources : "place_id"
  place_sync_runs ||--o{ place_import_candidates : "run_id"
  data_sources ||--o{ place_import_candidates : "source_id"
  places |o--o{ place_import_candidates : "matched_place_id"
  areas |o--o{ place_import_candidates : "matched_area_id"
  data_sources ||--o{ place_sync_runs : "source_id"
  countries ||--o{ place_sync_runs : "country_id"
  place_sync_runs ||--o{ place_sync_regions : "run_id"
  governorates ||--o{ place_sync_regions : "governorate_id"
  place_sync_runs ||--o{ place_sync_logs : "run_id"
  place_sync_locks {
    string lock_key PK
  }
  places ||--o{ place_status_history : "place_id"
  place_sync_runs |o--o{ place_status_history : "run_id"
```

## Eligibility and suppression

```mermaid
erDiagram
  countries ||--o{ place_eligibility_policies : "country_id"
  countries ||--o{ place_suppressions : "country_id"
  data_sources |o--o{ place_suppressions : "source_id"
  places |o--o{ place_suppressions : "place_id"
  place_eligibility_policies ||--o{ place_suppressions : "country_id, policy_version"
  places |o--o{ place_eligibility_history : "place_id"
  countries ||--o{ place_eligibility_history : "country_id"
  place_eligibility_policies ||--o{ place_eligibility_history : "country_id, policy_version"
```

## Media, place images and brand assets

```mermaid
erDiagram
  users |o--o{ media_assets : "owner_user_id"
  media_assets ||--o{ media_provenance : "media_asset_id"
  places ||--o{ place_images : "place_id"
  media_assets ||--o{ place_images : "media_asset_id"
  brands ||--o{ brand_assets : "brand_id"
  countries |o--o{ brand_assets : "country_id"
  media_assets ||--o{ brand_assets : "media_asset_id"
```

## Prices and opening hours

```mermaid
erDiagram
  places ||--o| place_budgets : "place_id"
  places ||--o{ place_prices : "place_id"
  places ||--o{ place_opening_days : "place_id"
  place_opening_days ||--o{ place_opening_intervals : "place_id, weekday"
  places ||--o{ place_opening_exceptions : "place_id"
  place_opening_exceptions ||--o{ place_exception_intervals : "exception_id"
```

## Ratings and reviews

```mermaid
erDiagram
  places ||--o{ place_reviews : "place_id"
  users ||--o{ place_reviews : "user_id"
  places ||--o| place_rating_statistics : "place_id"
  places ||--o{ place_external_ratings : "place_id"
  data_sources ||--o{ place_external_ratings : "source_id"
  place_reviews ||--o{ place_review_reports : "review_id"
  users ||--o{ place_review_reports : "reporter_id"
  users ||--o{ place_review_blocks : "viewer_id"
  users ||--o{ place_review_blocks : "author_id"
```

## Groups and invitations

```mermaid
erDiagram
  users ||--o{ groups : "owner_id"
  media_assets |o--o{ groups : "profile_media_id"
  group_members ||--o| groups : "id, owner_id"
  groups ||--o{ group_members : "group_id"
  users ||--o{ group_members : "user_id"
  groups ||--o{ group_invitations : "group_id"
  users ||--o{ group_invitations : "invited_by_user_id"
  users |o--o{ group_invitations : "invitee_user_id"
```

## Outings and participants

```mermaid
erDiagram
  groups |o--o{ outings : "group_id"
  users ||--o{ outings : "created_by"
  places |o--o{ outings : "selected_place_id"
  place_categories |o--o{ outings : "location_category_id"
  media_assets |o--o{ outings : "cover_media_id"
  outing_voting_rounds |o--o| outings : "id, current_round_number"
  outing_voting_round_options |o--o| outings : "id, current_round_number, winning_option_id"
  outings ||--o{ outing_participants : "outing_id"
  users ||--o{ outing_participants : "user_id"
  users |o--o{ outing_participants : "invited_by_user_id"
  outing_participants ||--o| outing_attendance : "outing_id, user_id"
  outing_participants ||--o| outing_arrivals : "outing_id, user_id"
  users ||--o{ saved_outings : "user_id"
  outings ||--o{ saved_outings : "outing_id"
```

## Voting and tie resolution

```mermaid
erDiagram
  outings ||--o{ outing_vote_options : "outing_id"
  places |o--o{ outing_vote_options : "place_id"
  place_categories |o--o{ outing_vote_options : "category_id"
  media_assets |o--o{ outing_vote_options : "cover_media_id"
  outings ||--o{ outing_voting_rounds : "outing_id"
  outing_voting_rounds ||--o{ outing_voting_round_options : "outing_id, round_number"
  outing_vote_options ||--o{ outing_voting_round_options : "option_id, outing_id"
  outing_participants ||--o{ outing_votes : "outing_id, user_id"
  outing_voting_round_options ||--o{ outing_votes : "outing_id, round_number, option_id"
```

## Outing drafts

```mermaid
erDiagram
  users ||--o{ outing_drafts : "user_id"
  groups |o--o{ outing_drafts : "group_id"
  outing_drafts ||--o{ outing_draft_guests : "draft_id"
  users ||--o{ outing_draft_guests : "user_id"
  outing_drafts ||--o{ outing_draft_places : "draft_id"
  places |o--o{ outing_draft_places : "place_id"
  place_categories |o--o{ outing_draft_places : "category_id"
```

## Saved places and personal locations

A user with personal locations has one personal default. First save creates it. Deletion selects a replacement in the same transaction or removes the selection when the last personal location is deleted.

```mermaid
erDiagram
  users ||--o{ saved_places : "user_id"
  places ||--o{ saved_places : "place_id"
  users ||--o{ saved_locations : "user_id"
  places |o--o{ saved_locations : "place_id"
  users ||--o| default_starting_locations : "user_id"
  saved_locations |o--o| default_starting_locations : "user_id, saved_location_id"
  saved_places |o--o| default_starting_locations : "user_id, saved_place_id"
  saved_locations ||--o{ saved_location_group_permissions : "user_id, saved_location_id"
  group_members ||--o{ saved_location_group_permissions : "group_id, user_id"
  users ||--o{ starting_location_overrides : "user_id"
  meetup_sessions |o--o{ starting_location_overrides : "meetup_session_id"
  outings |o--o{ starting_location_overrides : "outing_id"
  saved_locations |o--o{ starting_location_overrides : "user_id, saved_location_id"
  saved_places |o--o{ starting_location_overrides : "user_id, saved_place_id"
```

## Location privacy and consent

A group privacy record can carry visibility, a routing exclusion or both. Null visibility inherits the account default. Both group privacy and per-location group permissions depend on current membership.

```mermaid
erDiagram
  users ||--o| user_location_privacy : "user_id"
  group_members ||--o| group_location_privacy_overrides : "group_id, user_id"
```

## Smart meetup sessions

```mermaid
erDiagram
  groups |o--o{ meetup_sessions : "group_id"
  outings |o--o{ meetup_sessions : "outing_id"
  users ||--o{ meetup_sessions : "created_by_user_id"
  meetup_sessions ||--o{ meetup_participants : "meetup_session_id"
  users |o--o{ meetup_participants : "user_id"
  meetup_participants ||--o{ meetup_location_requests : "participant_id"
  users ||--o{ meetup_location_requests : "requested_by"
  meetup_sessions ||--o| meetup_preferences : "meetup_session_id"
  countries ||--o{ meetup_preferences : "country_id"
  meetup_preferences ||--o{ meetup_preference_governorates : "meetup_session_id"
  governorates ||--o{ meetup_preference_governorates : "governorate_id"
  meetup_preferences ||--o{ meetup_preference_categories : "meetup_session_id"
  place_categories ||--o{ meetup_preference_categories : "category_id"
  meetup_preferences ||--o{ meetup_preference_budgets : "meetup_session_id"
```

## Routing and recommendations

`shared_area` stores the calculated reachable region as a PostGIS multipolygon scoped to the calculation. Administrative area rows classify venue locations independently.

```mermaid
erDiagram
  meetup_calculations {
    uuid id PK
    int input_version
    geometry shared_area
  }
  meetup_sessions ||--o{ meetup_calculations : "meetup_session_id"
  meetup_calculations ||--o{ meetup_calculation_participants : "calculation_id"
  meetup_participants ||--o{ meetup_calculation_participants : "participant_id"
  meetup_calculations ||--o{ meetup_calculation_candidates : "calculation_id"
  places ||--o{ meetup_calculation_candidates : "place_id"
  meetup_calculations ||--o{ meetup_recommendations : "calculation_id"
  places ||--o{ meetup_recommendations : "place_id"
  meetup_recommendations ||--o{ meetup_travel_estimates : "recommendation_id"
  meetup_participants ||--o{ meetup_travel_estimates : "participant_id"
```

## Smart meetup discovery pagination

```mermaid
erDiagram
  meetup_sessions ||--o{ meetup_discovery_searches : "meetup_session_id"
  users ||--o{ meetup_discovery_searches : "requester_id"
  meetup_discovery_searches ||--o{ meetup_discovery_batches : "search_id"
  meetup_calculations |o--o{ meetup_discovery_batches : "calculation_id"
  meetup_discovery_batches |o--o{ meetup_discovery_batches : "search_id, previous_batch_id"
  meetup_discovery_searches ||--o{ meetup_discovery_results : "search_id"
  places ||--o{ meetup_discovery_results : "place_id"
  meetup_discovery_batches ||--o{ meetup_discovery_results : "search_id, batch_id"
  meetup_recommendations ||--o{ meetup_discovery_results : "recommendation_id, place_id"
```

## Chat system

```mermaid
erDiagram
  outing_participants ||--o{ chat_messages : "outing_id, sender_id"
  outing_participants ||--o| chat_reads : "outing_id, user_id"
  chat_messages |o--o{ chat_reads : "outing_id, last_read_message_id"
```

## Notifications and departure reminders

```mermaid
erDiagram
  users ||--o{ notifications : "user_id"
  groups |o--o{ notifications : "group_id"
  outings |o--o{ notifications : "outing_id"
  users |o--o{ notification_events : "recipient_user_id"
  groups |o--o{ notification_events : "group_id"
  outings |o--o{ notification_events : "outing_id"
  group_invitations |o--o{ notification_events : "group_invitation_id"
  notification_events ||--o{ notification_delivery_logs : "event_id"
  notification_events |o--o{ departure_reminders : "notification_event_id"
  outing_participants ||--o| departure_reminders : "outing_id, user_id"
```

## Account deletion and cleanup

```mermaid
erDiagram
  account_deletions {
    string account_key PK
  }
  account_deletions ||--o{ account_deletion_media : "account_key"
```

## Catalog and client synchronization

```mermaid
erDiagram
  catalog_state {
    string catalog_key PK
  }
  catalog_changes {
    bigint id PK
  }
```
