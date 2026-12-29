# Changelog

## 1.0.11 (Build 13)

- **Smart Meetup real road-network branching animation**: Added `GET /api/smart-meetups/:sessionId/road-network` reusing the existing `ValhallaClient` (`/expansion` + `/route`) with BFS intersection connectivity, orphan pruning, global segment deduplication, shared-road detection, and strict privacy filtering (only visible authorized origins; `HIDDEN` peers never exposed). Integrated `RoadNetworkBranchEngine` into the existing `ReachabilityMapLayer` inside `AppMap` with dedicated glow + crisp core layers for secondary branches, primary convergence trunks, shared overlapping roads, and leading wavefront tips, reduced-motion jump, and clean timer/CancelToken disposal.
- **Smart Meet participants widget removed**: Removed the participants app bar icon and top readiness status chip from `SmartMeetAppBar` / `GroupMeetupMapOverlays` while keeping map origin markers and location recovery intact.
- **Group Card unread active-outing filter**: Restricted `readGroupActivity` (backend) and `GroupsList` / `GroupCard` (Flutter) to display unread chat counts and message previews strictly for **unread** messages belonging to **active** outing chats (`draft`, `voting`, `confirmed` with open chat and unexpired end time).

## 1.0.10 (Build 12)

- **Voice notes reliability (`feature/voice-notes-reliability`)**: Hardened recording interruption handling (`VoiceRecordingError`), monotonic timer, and stale temp cleanup; split image/audio confirmation concurrency (`2` vs `16`) and MIME normalization; added HTTP Range (`206`) dev mock downloads; enforced single-use `audio_media_id`, `VOICE_MESSAGE_NOT_EDITABLE`, and detached `media_assets` archiving on delete; added account-scoped `ChatVoiceAudioCache` (`50 MB` / `100` files LRU), `localAudioPath` retry queue reuse, fresh signed-URL refresh on `401`/`403`, and Socket.IO `recover()` / fast-fail ack handling. See [docs/VOICE_NOTES.md](docs/VOICE_NOTES.md).
- **Discover & message cards v2 (`feature/discover-and-message-cards-v2`)**: Added additive `avatars` field on caller-scoped group responses (no migration required), Cairo Nightlife v2 `GroupCard` preview avatars and latest message previews, stacked/expandable `ChatNotificationCard` with section/unread counts, and Discover landmark resolution (`revealPlace`) plus `LandmarkAction.createOuting` ("Create Outing Here") handoff into Create Outing.
- **OpenAPI & notification fixes**: Registered the missing `"Settings"` tag in `backend/src/config/swagger.ts` so `scripts/validate-api-docs.ts` passes all `216` operations; added `NotificationsProvider.isHydrating` so `NotificationsList` does not render an infinite skeleton when signed out.

## Unreleased

- Database V2 defines the canonical country, governorate, area, and physical place hierarchy. See the [database guide](docs/DATABASE_ARCHITECTURE.md) for the storage and application compatibility contract.
- Smart Meetup backend search uses shared road-network reachability and measured journeys to rank venues. See the [search guide](docs/development/SMART_MEETUP_SEARCH.md) for current client compatibility and coverage constraints.
- Repository documentation has been synchronized with the current working tree. See the [documentation index](docs/README.md) for current references and evidence.

Use Git history for earlier changes and the associated reports for verification evidence. Release version and deployment status come from the corresponding release artifacts.
