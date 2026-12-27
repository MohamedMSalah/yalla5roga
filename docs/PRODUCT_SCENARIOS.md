# Yalla 5roga — Product Scenarios (Source of Truth)

> This document defines approved product requirements. Current behavior and acceptance evidence are covered by the [user scenarios](USER_SCENARIOS.md) and [application cutover report](database-v2/application-impact-report.md).

**Status:** Approved product behavior. Any conflicting implementation is a compliance issue until the product owner updates this document.

This file distinguishes:

- **Approved** — required product behavior (authoritative).
- **Current implementation** — what the codebase does today (update when code changes).
- **Known limitations** — verified gaps or unverified paths.
- **Open decisions** — only where approved text is silent.

---

## 1. Product overview

**Approved:** Yalla 5roga is an outing planning and coordination app for Egypt. Users create Group Outings or Special Events, invite members, vote on places, track attendance, chat, save outings/places, and receive push notifications.

**Stack:** Flutter (Provider, feature-first Clean Architecture, Dio) · Node.js/Express/Prisma · Neon PostgreSQL · Firebase Authentication · FCM.

**Rules:** Firebase is for authentication only. Neon is the source of truth for application data. No Flutter mock/demo data layers.

---

## 2. User roles and permissions

**Approved:** Outing-level roles are only **Owner** and **Member**. There is no Guest role.

| Role | Meaning |
|------|---------|
| Owner | Creator of that outing. Owns lifecycle and management for that outing only. |
| Member | Registered user who joined (accepted invitation or equivalent membership). |

Outing invitation statuses (`pending` / `accepted` / `declined`) track the outing guest workflow. An accepted outing guest becomes a member. Group invitations follow the explicit decision flow in section 3.

Owner auto **Going**. Owner cannot set attendance to Not Going / Maybe. Members cannot leave / remove themselves. Members cannot perform Owner-only ops.

```mermaid
flowchart LR
  Invite[Invitation pending] -->|accept| Member
  Invite -->|decline| Declined
  Create[Create outing] --> Owner
```

**V2 persistence:** Group ownership is scoped by `groups.owner_id`. An owner must be a member. Outing participation uses the `outing_participants` roster, including eligible group members after the application port.

---

## 3. Membership and invitation lifecycle

**Approved:**

1. Owner invites a user to an outing.
2. App generates a deep link for that invitation.
3. If app not installed → supported install flow when configured.
4. If unauthenticated → Login/Register, then restore deep-link destination.
5. Open outing; show accept/decline.
6. Accept → Member with normal permissions.

Must support: cold/warm start, auth/unauth, expired/invalid links, duplicate accept, already joined, auth cancel, post-login restore.

Group invitation creation always records `pending`, including invitations to registered accounts. A verified phone may link the invitation to its PostgreSQL account during signup/login/sync; linking does not accept it and creates no membership. The recipient explicitly accepts to create membership, or declines to preserve invitation history without membership. Pending unlinked invitations are discoverable only through the current Firebase-verified phone. No typed profile phone grants access. Existing active memberships are preserved. The owner-only direct member-add endpoint remains a distinct operation and cannot assign `owner`.

Group share links (`yalla5roga://invite` or HTTPS) restore the invitation destination after authentication. With recipient consent and a configured WhatsApp Business provider, the backend queues the existing invitation template. Delivery availability does not decide membership.

**Approved (owner clarification, 2026-11-14):** Create Group and Add people require one initially unchecked confirmation: the selected people agreed to receive a WhatsApp invitation if they do not already use the app. Both submit actions remain disabled until checked. Changing phone input, calling code, or selected recipients clears confirmation. Create never infers consent from an unknown phone. Existing verified app users retain pending in-app invitations; only non-users are eligible for the consented WhatsApp send. A separate assertion that recipients are non-users is not required.

---

## 4. Outing types

**Approved (Phase 4 owner clarification, 2026-11-14):** Special events support `birthday`, `wedding`, `celebration`, and `other`; `group_id` is optional. A selected group requires accepted creator membership and follows existing group participation/authorization. Independent events retain app-member and phone-contact invitations. All four remain `special_event`, never `occasion=none`.

**Approved:** `group` outing and `special_event` share members, voting, attendance, chat, notifications, lifecycle, saved outings where applicable. No separate voting/attendance systems per type unless explicitly required later.

Special-event organizers may send a WhatsApp invitation to phone contacts who agreed to receive it. The invitation gives the event name, local date and time, venue, a Google Calendar link and an optional link to try Yalla 5roga. These guests can attend without an app account. Phone invitations do not grant outing membership.

---

## 5. Outing lifecycle

### Outing card inventory and scope

The original entry points were Home Next Up (`featured_outing_card.dart`), Happening Now and history (`OutingsList`), feed previews and their two full-list routes (`outing_preview_card.dart`), group vote and upcoming previews (`group_details_outing_card.dart`, `group_upcoming_outing_card.dart`), full group voting (`active_vote_card.dart`), group history, saved items and drafts (`OutingListTile`), and the invitation target (`OutingInvitationTarget`). Group activity, chat, notification rows, creation forms and the detail description are not outing summaries. Search has no independent outing card.

The shared card uses a leading calendar tile, title, group or relevant context, time and lifecycle badge. The Outings tab lists all active votes and upcoming outings inline. Home and group section navigation stays separate. A ballot summary, a known invitation or RSVP, and saved-item removal remain independent of the lifecycle badge. The local QA checkout keeps Arabic and English previews in both themes under `docs/development/outing-cards/`. Missing attendance data does not imply a refusal.


Groups may contain any number of outings, including overlapping schedules and multiple outings in the same lifecycle state. Group membership grants access to each group outing. Attendance, place options and votes, arrivals, and chat are scoped to the individual outing.

**Approved core states:** `draft` → `voting` → `confirmed` | `cancelled`. Optional `past` / archived must not reopen voting.

| State | Rules |
|-------|-------|
| Draft | Prepare outing; chat OK; owner manages info |
| Voting | Vote/change votes; owner manages candidates before deadline; chat OK; attendance independent |
| Confirmed | Voting closed; winning place locked; chat OK |
| Cancelled | Owner-only cancel; voting locked; notifications |

**Integrity:** Confirmed never returns to Voting. Cancelled never reopens voting. Backend enforces transitions.

At its scheduled start, an outing moves from the Outings tab to **Settings → Outing history**. Cancelled and completed outings also appear in history. Outing details remain accessible from history for features such as arrival check-in when eligible.

```mermaid
stateDiagram-v2
  [*] --> draft
  draft --> voting
  voting --> confirmed: uniqueWinner_or_tieBreak_or_ownerConfirmation
  voting --> cancelled: creatorCancel
  confirmed --> past: completionJob
  confirmed --> cancelled: ownerCancel
  cancelled --> [*]
```

---

## 6. Voting deadline

**Approved:** Every outing that uses voting **must** have a voting deadline set by the Owner at creation. Deadline is mandatory.

When deadline expires (server authority):

- Close voting; count submitted votes only.
- Zero votes → tie_pending with every current-round candidate; require creator intervention.
- Unique highest → confirm with winner.
- Tie → tie_pending until the outing creator chooses random resolution or revote.

Voting remains active until the backend deadline; members may change/remove their multi-location ballot until closure, even when everyone has voted.

Use server time; do not trust device clocks for closure.

**Current implementation:** The deadline job closes current-round ballots; creation validates a future `vote_ends_at` before scheduled start.

---

## 7. Eligible voters

**Approved:** Owner + accepted Members. Pending invitations and non-members are not eligible. Attendance does not control eligibility.

Same definition for vote APIs, current-round participation, deadline resolution, Flutter UI, and relevant notification recipients.

**Current implementation:** Owner + outing participants + group members of `outing.group_id`. Pending invitations excluded.

---

## 8. Voting rules

**Approved:**

- **Phase 3 owner-approved change (2026-11-14):** A voter may select multiple proposed locations in one ballot. Each selected option is unique for `(outing_id, user_id, option_id, round_number)`; duplicate selections cannot multiply votes.
- Before close: submit the full selection atomically; allow removing selections. Participation counts distinct eligible voters with a nonempty ballot. The backend resolves only at the deadline.
- After close / confirmed: reject votes and changes.
- The creator can confirm a proposed option while the outing is still awaiting a venue. The backend closes voting and locks the chosen place. When the vote resolves first, the approved unique-winner, tie-break and zero-vote rules apply.
- Tie → outing creator chooses backend crypto RNG among persisted tied leaders, or a new round restricted to those leaders. Flutter only reveals a persisted winner.
- Zero votes at close → creator intervention with every current-round option eligible.

---

## 9. Candidate place changes before deadline

**Approved:** Owner may modify candidates before deadline. Any approved candidate-set change **resets all votes** in one transaction, keeps original deadline, notifies members that options changed / voting restarted. Description-only edits must not reset votes. Concurrent vote + modify must not corrupt results.

---

## 10. Place after confirmation

**Approved:** Winning place is locked. No API or Flutter action may change confirmed place / leave `winning_option_id` inconsistent with location.

---

## 11. Attendance

**Approved statuses:** `going` | `not_going` | `maybe`.

Owner auto Going; Owner cannot change away. Members update own status. Independent of vote counts and eligibility. Notifications per recipient policy.

**Physical arrival:** A scheduled outing needs a confirmed, pinned venue. Opening the outing during its arrival window triggers foreground GPS verification subject to device permission. Current group members follow the same rules, including the creator. RSVP choices have no effect on arrival eligibility. A recent, sufficiently accurate GPS fix within the allowed radius verifies the participant’s own arrival. The roster displays verified and unverified participants separately from RSVP and place voting. Location problems are visible on the affected device.

---

## 12. Chat

**Approved:** Available in draft, voting, confirmed. Chat sending, editing and deletion close two hours after `scheduled_at`, or immediately when status is past/cancelled. Completed outings retain readable chat history and must reject mutations. Current participants may delete only their own messages while open, and edit only their own messages during the first minute after the server send time. At 60 seconds editing is closed. Own-message options appear on long press; the text-only composer has Send and @mention controls, with no recording or attachment button. Cancelled sending remains blocked. Owner and Members may send when open. Membership + authZ on backend.

---

## 13. Owner permissions matrix

| Operation | Owner | Member |
|-----------|-------|--------|
| Create outing | Yes | Yes |
| Edit permitted outing details | Yes | No |
| Add / modify candidates before deadline | Yes | No |
| Tie-breaker | Yes | No |
| Cancel outing | Yes | No |
| Permanently delete outing | Yes, with confirmation | No |
| Own attendance | Remains Going | Yes |
| Vote (if eligible) | Yes | Yes |
| Send chat | Yes | Yes |
| Remove another member | Per approved membership rules | No |
| Leave outing | N/A | No |
| Change confirmed winning place | No | No |

Backend enforces all rows; Flutter visibility is not authorization.

---

## 14. Notifications and FCM

**Approved events:** new invitation; invitation accepted (where applicable); outing details updated; candidate places changed; voting reset; attendance changed (policy); new chat (preferences); voting closed early; deadline reached; unique winner; tie-break winner; confirmed; cancelled.

**Tap destinations:** Group creation and updates open Group Details. Outing creation, updates, and reminders open Outing Details. Chat opens the related outing chat; message and mention pushes focus and highlight the referenced authorized message. Place votes open Place Voting. Attendance votes open Attendance. Member joins and departures open Group Details. Group invitations open Invitations; outing invitations open Invitations with the specific authorized outing card, which opens its existing invitation decisions when tapped. Opening a notification marks its inbox item read, and Back returns to the previous screen. Access follows the destination's existing authorization rules.

**Infrastructure:** FCM token register/refresh; multi-device; invalid token handling; outbox → worker → real Push sender (Firebase Admin); retries; idempotency; delivery failure logging. Persisted notification rows alone do not prove push delivery.

---

## 15. Saved outings and places

**Approved:** Backend APIs + Neon. Survive restart, logout/login, device change, reinstall. SharedPreferences must not be the only source of truth. Duplicate prevention + authZ.

---

## 16. Authentication and deep links

**Approved:** Login and registration use phone number and password. Registration requires Firebase phone OTP proof verified by the backend. Login requires the application password and proceeds without OTP. Google, Apple, and email login are removed. Firebase ID tokens are verified by the backend. Deep-link destinations must survive auth.

**Current implementation:** Signup verifies the client's Firebase phone OTP ID token on the backend, matches the normalized number and retains the verified UID. Pending group invitations link to that account after verification. Previously split signup identities can be repaired through Settings phone verification while keeping their PostgreSQL IDs and data.

---

## 17. Database expectations

Critical constraints: one selection per user/outing/option, one membership / saved outing / saved place per user-resource; winner belongs to same outing; valid lifecycle / attendance / invitation enums; notification event idempotency (`event_key`).

---

## 18. Backend API expectations

REST under `/api`, snake_case bodies, Firebase Bearer auth, use-case authZ, transactional vote/candidate/lifecycle mutations, consistent errors. Prefer improving existing endpoints over duplicates.

---

## 19. Flutter user journeys

UI → Provider → Repository → Remote DataSource → API → Backend → Neon. No mock repositories. Loading / empty / error / success states for each journey. Refresh after mutations. Deep-link restore after login.

---

## 20. Error and edge cases

Invalid/expired invites; duplicate accept; already member; vote after close; unauthorized owner ops; deadline boundary requests; concurrent votes/close/tie-break/candidate replace; invalid FCM tokens; inaccessible saved resources.

---

## 21. Acceptance criteria

Compliant only when schema, constraints, APIs, authZ, invites/deep links, voting/deadline, candidate reset, confirmed lock, attendance independence, chat states, FCM E2E, saved Neon persistence, Flutter wiring, concurrency tests, device E2E (or honest NOT RUN), and docs are synchronized. Critical missing/unverified → **PARTIALLY COMPLIANT**.

---

## 22. Scenario test matrix

| ID | Scenario | Focus |
|----|----------|-------|
| A | Create Group Outing | Owner, deadline, Going, lifecycle, chat |
| B | Create Special Event | Same features as A |
| C | Invitation + deep link | Auth restore, accept → Member |
| D | Voting | Upsert, eligibility, counts |
| E | Candidate modification | Reset votes, notify, deadline preserved |
| F | Ballot completion before deadline | All voted → remain open until deadline |
| G | Deadline closure | Winner / tie / zero-vote creator intervention |
| H | Tie-breaker | Owner RNG, idempotent |
| I | Attendance | Independence from votes |
| J | Chat | Draft/voting/confirmed/cancelled |
| K | Owner permissions | Backend rejection of unauthorized |
| L | Saved outings/places | Neon persistence |
| M | Notifications | Outbox → FCM |
| N | Deep-link edge cases | Cold/warm, invalid, duplicate |

---

## Known limitations

**Current implementation (2026-11-11, requested offline-first support):** Previously loaded account-scoped groups, outings, member profiles, votes and chat can be viewed from bounded local caches. Cached startup is followed by foreground REST synchronization. Only chat sends have durable offline replay with backend UUID deduplication and permanent conflict rejection. Scoped socket invalidations refresh affected Providers. Offline snapshots cannot prove current access; authenticated backend responses remain authoritative. See ADR-014 and `audit/OFFLINE_REALTIME_REPORT.md` for test evidence and limits.

Track live status in [`docs/audit/`](audit/). Device E2E and real FCM delivery may remain NOT RUN until a device/Firebase test environment is available.

## Open decisions

None that conflict with approved text above. Group-outing eligibility includes members of `outing.group_id` as accepted Members for that outing’s group context (implementation convenience documented here; not a third role).


## Approved chat and background refresh behavior — 2026-11-11

The owner requests silent background synchronization with no global loading or connection banner. Socket.IO invalidations update affected providers; reconnect/resume reconciles missed changes without polling. Cached content remains visible offline. Chat alone shows Connected after authenticated transport and room-join acknowledgement, Reconnecting during recovery, or Offline when unavailable. Each message group shows the Neon sender name and avatar, with localized “(You)” for the current user; consecutive messages from that sender share the compact group treatment. Selecting an @mention identifies a current chat participant by stable user ID, highlights the name, and notifies that member once per message; self-mentions never notify the sender. Notification navigation opens the regular outing chat. The owner-approved Android push extension (2026-11-14) supersedes the earlier ordinary-chat-only tap policy: message and mention pushes focus and highlight the referenced authorized message within the existing chat.

## Password recovery — owner-approved 2026-11-11

Login offers Forgot Password → registered phone → Firebase SMS OTP → new password and confirmation → Login. The backend alone authorizes recovery from fresh verified phone proof, bound to the existing Firebase UID and matching Neon phone. A five-minute, single-use authorization is required to change the existing bcrypt credential. No new password store, Firebase UID, or Neon account is introduced by the backend. Existing sessions and account data retain their behavior.

Recovery requires an existing Neon password and an enabled Firebase identity with the same verified phone. Legacy unbound/split identities and Firebase-only password accounts require support or the existing authenticated Settings repair path. Recovery must not silently merge them. Unregistered/unavailable numbers share a clear error. OTP requests have a 60-second UI/server preflight cooldown, with shared server attempt limits and Firebase SMS abuse controls. Actual SMS sending remains Firebase-owned.

## Confirmed audit corrections — 2026-11-13

The owner requested explicit group invitation acceptance in this implementation task; this supersedes the former automatic membership linking rule. Chat remains text-only. Initial outing status is derived by the server: `voting` with initial options, `confirmed` with a fixed venue, otherwise `draft`. Saving a form draft uses `outing_drafts` and does not publish an outing.


## Presentation foundation — owner-approved Phase 1 (2026-11-13)

The Flutter foundation uses a Modern Social violet design with complete light/dark themes, Cairo for Arabic and Inter for English. The app follows the device language and theme initially. The App Language button switches directly between English and Arabic and remembers the choice. Settings preserves explicit appearance choices. The existing Home, Groups, Outings, Discover and Settings destinations use a floating pill navigation bar with persistent visited-tab state. Existing functionality, business rules, routes and deep links retain their contracts. Feature screens are not redesigned in this phase beyond shared foundation composition. Verification is static; visual/device coverage is not asserted.


## Phase 3 outing presentation — 2026-11-14

The Outings tab shows active location ballots and upcoming plans with status, countdowns, New Outing and History actions. History classification still uses scheduled start or terminal status; it does not imply RSVP or arrival eligibility. Creation uses Location (shared map and removable selections), Details (selected place artwork, title, group, schedule and deadline), and Review (gallery, summary, edit links, create and draft actions). Group Details preselects its group. A single venue is displayed without a competition; multiple candidates support a submitted multi-selection ballot. Actual GPS arrival stays separate from Going/Maybe/Not Going. No winner or tie-break decision moves to Flutter.


## Voting deadline selection — owner-approved 2026-11-14

Details offers Hours (1, 2, 3, 6, 12, 24) and Days (1, 2, 3, 5, 7) when two or more places are selected, with one duration selected. Show the estimated local end date/time, disable durations that cannot finish before the outing starts and block submission while invalid. Preserve the duration between steps and in saved drafts. The submitted duration starts at the actual request boundary. Send the existing absolute vote_ends_at in UTC ISO-8601, with existing vote_deadline_hours metadata. Backend creation requires a future deadline strictly before scheduled_at when a start is supplied. The existing 1–72-hour metadata/check range expands to 1–168 hours without new columns/endpoints. Post-create confirmation shows the canonical deadline returned by the server.


## Unanswered RSVP and live voting time — owner-approved 2026-11-14

The default RSVP for a member who has not replied is **No response** / **لم يرد بعد**. A missing saved RSVP is this default, never Maybe or Not Going. The creator still starts Going. “Who’s going” lists all current accepted participants, including unanswered members; pending invitees are not participants. Location votes do not imply an RSVP and RSVP does not create place votes. The voting card displays live time remaining in days/hours/minutes/seconds and shows Voting ended when the deadline passes or the backend closes voting.


## Phase 5 chat and inbox presentation — 2026-11-14

Outing-only chat uses grouped sender bubbles, localized timestamps/date separators, a text-only composer and current-member mention suggestions. Pending sends remain in the existing durable UUID queue; failed sends expose Retry. Completed/cancelled/two-hour-closed chats hide all message mutations. The inbox supports All/Unread, unread count, event titles/icons, read state and explicit loading/empty/error recovery. Reply and Mark as read use authenticated native actions where the platform infrastructure supports them. Android data-only FCM now uses the local native notification renderer and background action dispatcher; actual OS delivery/actions remain manually unverified. iOS category actions and the native response bridge require later device verification.


## Android system push extension — owner-approved 2026-11-14

Android system notifications complement the PostgreSQL inbox and existing Socket.IO synchronization. FCM delivers data-only Android events; the existing local-notification plugin renders category channels, MessagingStyle chat, conversation grouping, Direct Reply and Mark as Read, plus pending group invitation Accept/Decline. Only confirmed backend responses complete actions. Replies use a durable, account-bound clientMessageId and the normal chat send API; failures retain a bounded draft/retry record. Read actions affect only the relevant conversation. Lock-screen message previews default to hidden. Current foreground chat suppresses redundant system alerts.

Group invitations remain pending through verified signup/login/sync; membership and its confirmation notification require explicit acceptance. Decline retains history. New group/membership/outing/voting/RSVP/arrival events use the existing durable outbox. Reminder jobs respect current access, deadline/schedule, confirmed pinned venue and attendance window; no notification action can create physical presence. RSVP is independent of voting. This app has no separately configured RSVP deadline, so no RSVP-deadline reminder is fabricated. Confirmed venues retain the existing immutable policy; valid winner/tie-break/owner-confirmation transitions notify without reopening a confirmed outing.

Android execution in foreground/background/terminated states, permission denial, RemoteInput, badges, privacy and OEM restrictions require manual device verification. Implementation and HTTP/OpenAPI evidence are recorded in [Android push audit](audit/ANDROID_SYSTEM_PUSH.md).


## Places catalog, synchronization and filters — owner-approved 2026-11-14

The Overture-primary catalog, complemented by Geofabrik OpenStreetMap data, covers the administrative boundaries of Cairo (EG-C) and Giza (EG-GZ), including their eastern/western new cities; district names never define import coverage. Categories and place vibes are bilingual, extensible database definitions. The existing four-value outing vibe remains a compatibility field for outing creation/history; it is distinct from the many-to-many place vibes. Discover and Create Outing share the same dynamic definitions, multi-category/multi-vibe filters, search, nearby distance, pagination and map results. Filters remain in the route's provider across wizard/map navigation. Default recommendations contain active places only. Historical details label temporary closure, permanent closure and unverified availability.

Source identities are `(source, source_type, source_id)`. Source=manual and curator-managed records are never overwritten. Source tags may support objective category/vibe assignments; romance, affordability and work suitability cannot be inferred from category alone. Explicit retired/demolished/removed feature evidence can permanently close an OSM identity; disused/ambiguous `opening_hours=closed` is temporary. Current supported source tags may reopen it. Absence counts only in successful complete cycles; three consecutive covered absences mark an otherwise available identity unverified. Errors, partial/limited imports and dry runs never advance absence counters. Referenced places are archived, never hard-deleted. New outing/catalog candidate IDs reject permanently closed places on the backend while historical references remain readable.

Owner update, 2026-11-15: imports and synchronization are manual only. Weekly/automatic scheduling, the protected scheduler endpoint and the seven-day due gate are removed. Initial imports have no implicit cap; --limit is explicit validation only. Overture uses current basic_category/taxonomy fields; Geofabrik supplies Egypt POIs and administrative polygons. High-confidence, validated catalog entries are active unless explicit closure evidence exists; active is catalog eligibility, not a claim that the venue is open now. Unknown operating status, hours, prices and images remain unknown. Per-source provenance and license notices are retained. See [current operations and verification](audit/PLACES_INGESTION.md).


## Saved place cards and filter — 2026-11-14

Place cards expose Save/Unsave bookmarks. My Saved adds a Places filter alongside the existing saved outing and draft views; saved places open their current details and can be unsaved there. Bookmarks persist in the existing account-owned Neon saved_places relation.


## Discover map-first experience — owner-approved 2026-11-14

The existing Discover tab is entirely an interactive custom MapLibre map behind floating bilingual database search, multi-category/vibe filters, nearby place cards and the unchanged bottom navigation. Pins and the snapping horizontal carousel represent active database places and share one selection. Pin/card/result selection focuses and highlights the same place; swiping to a centered card synchronizes selection. Only the explicit Create Outing Here action opens the existing preselected-place wizard. Group selection and all creation/review/publication decisions remain in that flow; selecting a place never publishes. There is no separate map route or vertically draggable Discover results sheet. Manual exploration remains available without location permission, and cached places/images remain usable offline.


## Home, startup permissions, group leave and Settings — owner-approved 2026-11-14

Home shows up to eight cached active place recommendations. After foreground location resolves, the app can display a random nearby sample from the backend. The general sample stays visible while location resolves and whenever nearby places are unavailable. Startup still requests notification access before foreground location. See All opens Discover. Tapping a recommendation opens Discover with that place selected on the map and in the carousel.

Group Info uses Leave Group for eligible members and a separately labeled Delete group action for the group’s sole owner when they are its only active member. Confirmation names the group. The client refreshes the roster before sending the confirmed operation. A last owner with other members cannot leave. The backend atomically checks sole membership, ownership and the absence of outings before deletion. Pending invitations do not count toward active membership.

Settings removes the separate Change Photo and Account Information rows. Edit Profile/avatar editing remains. Notifications saves the existing per-account pushEnabled preference, with immediate pending feedback, failure rollback and OS permission handling for enabling. Dark mode shows a moon; light mode shows a sun. Turning off push does not delete notification history or disable inbox synchronization.

**Settings contact and developer profile (owner-approved 2026-11-21).** All app communications use the official address configured in `AppConfig.contactEmail`. Contact Us supports general support, bug reports, feature suggestions, privacy and safety, account and data deletion, and Privacy Policy or Terms & Conditions enquiries. The form opens a prefilled draft in the user’s email app and offers an address copy action. About Developer is a localized personal introduction with the app’s story, configured professional links and the same email address.


## Notification action and arrival timing — owner-approved 2026-11-14

Notifications exposes the text action “mark all as read” on the right of its app bar, retaining the existing per-user read behavior and All/Unread filters. Indeterminate linear loading bars are removed throughout the Flutter app; actual vote/result progress is data, not loading. Opening outing information before scheduled start must not start Who’s arrived roster/GPS searching. Arrival monitoring begins only at the scheduled outing time while its screen is visible/foregrounded, and retains existing backend eligibility/window/venue/GPS rules. Before start a localized waiting message is shown. RSVP remains separate from physical arrival.

## Owner-approved on-demand realtime policy — 2026-11-15

The owner requests Socket.IO only while an active feature needs realtime. Current chat, group/outing details and arrival viewers share one connection; final release disconnects it, and inactive/background/offline states suspend it regardless of ownership. Resume reconnects only when needed. Lists retain cached data and revalidate on opening. Cached chat appears before missed-history REST recovery; existing messaging, mentions, edits/deletes, read receipts, API integration and offline send queue remain. This refines the earlier silent background refresh wording: silent foreground recovery remains, but the app does not retain a background Socket.IO connection. Static/HTTP verification is recorded in [SOCKET_LIFECYCLE](audit/SOCKET_LIFECYCLE.md); device and live socket behavior remain unverified.


## Multi-branch places — 2026-11-15

V2 catalog rules and provenance are maintained in the [database architecture](DATABASE_ARCHITECTURE.md). Preserve place identity and provider attribution within V2. Historical place IDs need cache invalidation when the catalog generation changes.
GET /api/places accepts brand_id; GET /api/place-brands/:id and /:id/branches expose metadata and paginated physical branches. Nearby and detail DTOs carry brand/branch metadata. Flutter reuses catalog Provider/repository/cache queries for explicit branch selection; map pins and outing payloads retain physical IDs and coordinates. No category/vibe defaults are inherited. Existing manual import operation is retained; no weekly scheduler is restored.

Verification: ten requested scenarios passed through served Swagger/HTTP against local PostgreSQL/WASM, migration applied twice, 15 catalog logic tests passed, TypeScript and Prisma validation passed. Targeted Dart analysis has no errors/warnings and three existing style infos. Flutter runtime, themes/locales/sizes/input states and device/realtime behavior were not exercised. See audit/PLACE_BRANCHES_OPENAPI_RESULTS.json and audit/PLACE_BRANCHES_MIGRATION_DEPLOYMENT.json for deployment status.


## Location tie resolution — owner-approved update, 2026-11-15

This request replaces the older zero-vote cancellation and all-voted early-closure policies. Location voting remains open until its backend deadline. Main outing lifecycle status remains separate from voting state. The authenticated outing creator (`created_by`) alone chooses random selection or revote; group ownership grants no permission. RSVP and GPS arrival are independent and never reset.

For 2+ eligible locations, a unique positive leader confirms automatically. Tied leaders enter `tie_pending`; zero votes also enter `tie_pending`, retaining every current-round candidate. A single proposed venue keeps explicit creator confirmation. Random selection uses backend crypto RNG and a locked transaction; repeat requests return the persisted random winner. Revote creates an empty next round containing only persisted tied candidates, with a future deadline within seven days and strictly before scheduled start. Repeated ties require creator intervention again. Confirmed/cancelled/completed outings cannot reopen.

## My Locations and starting point — owner-approved 2026-11-26

Users manage personal locations in Settings → My Locations. Saved locations appear first, with the default highlighted, followed by Change Default Start Location, Location Privacy, inline Default Transportation and Add Location. The shared Add/Edit form offers Home, Work, Gym, University, Parents’ House and Custom. All names are editable. Users can search for an address or place, select a point on the map, or use foreground GPS. Valid coordinates remain saveable without a resolved address.

First Location Setup saves a named point as the account-wide default automatically. Home, Work, Gym, University, Family Home and Custom Location use the established personal location types. Manual names survive category changes. A map gesture, a search result or an explicit GPS fix is required. The initial map center is never saved implicitly. Optional address resolution cannot block a valid coordinate selection. This flow grants no routing or sharing consent.

The first personal location becomes the default. Deleting it selects the oldest remaining location, with the ID breaking a tie. Every authenticated user (new or existing, regardless of prior onboarding state) must have at least one valid saved location. Deleting the last saved location is allowed and immediately redirects the user to the mandatory location setup screen — blocking back navigation, deep links, and cached onboarding bypasses — until a new saved location is confirmed by the backend. The backend derives `locationOnboardingCompleted` / `location_onboarding_completed` from actual saved locations and keeps the column transactionally synchronized on insert and delete. Failed API requests are never interpreted as an empty saved locations list. Account-scoped SQLite restores saved locations on the device for offline startup when a valid default and its matching saved location are already cached, and reconnects revalidate against the backend.

The My Locations map layer shows the owner's personal locations and the effective default in Discover and outing maps. A map user may select a point for the current session independently of the saved default.

Account and saved-location transportation preferences are used by supported outing travel workflows. Smart Meetup uses authorized locations for search and lets the member compare transportation options for a selected result.

## Smart Meetup location privacy

Location Privacy and Group Settings open the same group privacy picker. Members can choose Exact, Approximate or Hidden for themselves, or inherit their account preference. Approximate is the initial account preference. Existing saved-location restrictions can further limit sharing. Group administrators manage the group and each member controls their own location visibility.

Internal routing requires a current saved-default opt-in or explicit consent for a temporary point. A Hidden member can participate in a calculation with that consent. Readiness returns an authorized exact marker, a stable generalized area or no origin. Other members receive no private labels, addresses, route geometry or individual travel estimates.

## Group Smart Meetup

Accepted members open Smart Meet from Group Details. The app explains the internet requirement if they are offline. Smart Meet opens a single map and verifies the session before showing authorized starting points. The participants sheet shows who is ready and helps the viewer reach My Locations when they need to set up their own location. The server includes eligible participants automatically and indicates when only some members contributed.

Group Smart Meet searches the shared geographic area calculated from authorized starting points. The filter chips default to All categories, Any budget, Any rating and Balanced. Filter edits stay in the viewer's draft until they press Start Search. Existing callers can still use the geographic and opening-hours filters. The API returns up to ten ranked venues by default and appends up to 50 distinct venues for the same inputs.

The same map shows live discovery stages and lets the search initiator cancel the active batch. Activity pulses accompany visible participants. The geographic shared area appears when the backend authorizes its geometry for the viewer. Current members see the same ranked pins for a search. Search for More Places appends to that search and keeps the existing pins in order. Members can recover their search after reconnecting. Changes to verified participant inputs or shared session preferences supersede the earlier results.

Tapping a pin opens a dismissible card with place details and an action to use the place for an outing. How to get there loads the signed-in viewer's available routes in duration order, with a Best chip for the fastest. Multi-place selection keeps the existing voting workflow.

## Quick Meetup

Quick Meetup lets a signed-in planner add temporary guest points without a group or guest accounts. The planner alone can access the session and manage its guests. The current group-only backend does not serve standalone sessions.

## Temporary starting location and transportation

Registered participants can choose a temporary starting point for Group Smart Meetup. Individual outings also support transportation overrides. A temporary point requires explicit context-specific consent. Reset returns to authorized defaults. The choices expire with the plan. Voting candidates, confirmed venues and permanent defaults are preserved.

Outing Details no longer displays the starting point editor or the departure reminder card. Departure reminder preferences (toggle and preparation time) are configured exclusively in app Notification Settings (`Settings → Notifications`).


## Place ratings and reviews

Ratings belong to individual catalog branches. A signed-in user can submit one integer rating with optional public written feedback, edit it while the branch accepts ratings, or remove it. Visible ratings contribute to a shared average and star distribution. Review reports support moderator triage and users can hide another author's written reviews for their own account. Private places and manually pinned venues have no public rating. Catalog refresh and archival preserve reviews.

Discover offers Top Rated and minimum-rating filters. Top Rated uses Bayesian weighted ranking for eligible branch ratings. Place cards show the branch's actual average and count.

## Group Card activity counters

Group Cards show independent counts for unread outing chat messages, unseen group outings and unseen active place-voting rounds for the current member. Opening Group Details leaves the counts unchanged. Displaying the relevant chat messages, outing details or voting options records the corresponding receipt. The app keeps eligible display receipts offline and replays them during account sync. [Activity API and rules](API_CONTRACTS.md#group-activity-counters-and-receipts)
