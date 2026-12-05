# Yalla 5roga — Notifications

> **V2 implementation.** PostgreSQL stores the inbox, normalized preferences, token registrations, leased outbox and delivery logs. Authenticated HTTP checks and synthetic delivery tests run against isolated PostgreSQL. Device delivery and hosted-provider sign-off remain separate deployment checks. [Application cutover](database-v2/application-impact-report.md).

Account deletion removes the departing recipient's inbox, push registrations and matching outbox events. It deactivates notifications for removed invitations and redacts copied chat previews in other recipients' inboxes while preserving their history. Delivery already accepted by a provider follows that provider's retention.

FCM registration upserts on the globally unique token. The same device token can move between accounts in one write. The user lookup index supports push delivery. Inbox history and delivery attempts persist separately in Neon.

| Metadata | Value |
|----------|-------|
| Last verified | 2026-11-10 |
| Documentation version | 1.0.0 |
| Implementation status | Transactional inbox/outbox + Android background actions implemented; **device FCM delivery NOT RUN** |
| Needs verification | End-to-end push on iOS/Android; WhatsApp provider in each environment |

## Architecture

```mermaid
flowchart LR
  Trigger[Use case / vote resolution] --> Fanout[outing-notifier / publisher]
  Fanout --> Inbox[notifications table]
  Fanout --> Outbox[notification_events]
  Special[Special-event create transaction] --> Outbox
  Outbox --> Worker[notification-worker.job]
  Worker --> Push[PushChannel]
  Worker --> WA[WhatsAppChannel]
  Worker --> Logs[notification_delivery_logs]
  Push --> FCM[Firebase Cloud Messaging]
  FCM --> Tap[Flutter notification tap]
  Inbox --> Tap
  Tap --> Shell[Authenticated MainShell]
  Shell --> Target[Authorized destination]
  Shell --> Read[Mark inbox item read]
  FlutterReg[Flutter FcmProvider] --> TokenAPI[POST /api/users/cuser/fcm-token]
  TokenAPI --> Tokens[user_fcm_tokens]
  Tokens --> Push
```

## Device token registration

| Step | Component |
|------|-----------|
| Request permission / getToken | `FcmMessagingService` |
| Register with API | `FcmTokenRemoteDataSource` → `POST /api/users/cuser/fcm-token` |
| Unregister | `DELETE /api/users/cuser/fcm-token` |
| Persist | `user_fcm_tokens.token` globally unique, associated with the account from the Bearer session |

Definitive unregistered-token errors invalidate the still-owned token row. The retention task purges invalidated rows. A later registration can reactivate the token and update its renderer version.

## Delivery mechanism

1. Domain code calls `notifyOutingParticipants` / publisher with `eventType` + `eventKey`.
2. Writes in-app `notifications` row (idempotent on `event_key`).
3. Enqueues due `push` or `whatsapp` events in `notification_events`. The internal `realtime` channel also uses the outbox for Smart Meetup session and version metadata. Its socket-only delivery bypasses the inbox and provider delivery logs.
4. The worker claims due rows with a lease. Completion and retries require the same lease token. Expired rows become `cancelled` and exhausted rows become `dead`.
5. Delivery attempts logged in `notification_delivery_logs`.

In-process interval worker (`startNotificationWorker`) — not a separate Redis queue.

## Event types

Database V2 persists string event identifiers in `notifications.type` and `notification_events.event_type`. The [event producers](../backend/src/services/notifications) and [push payload resolver](../backend/src/services/notifications/resolve-push.ts) define current behavior.

| Event | Typical trigger | Status |
|-------|-----------------|--------|
| `group_invite` | Pending group invitation | Eligible verified accounts receive in-app notifications and push. A phone-only invitation persists for account linking after phone verification. |
| `outing_invite` | Registered guest or special-event phone invitation | Push for registered guests. The API can return click-to-chat links for opted-in phone guests. |
| `outing_updated` | Candidate changes / outing updates | Implemented (vote reset messages) |
| `attendance_changed` | Member attendance upsert | Implemented (owner notified) |
| `chat_message` | Send chat | Implemented fan-out path |
| `voting_closed_early` | Legacy event retained | No new early-closure producer |
| `voting_deadline_reached` | Deadline job | Via resolution notifications |
| `winner_selected` | Unique winner | Via resolution |
| `tie_break_selected` | Tie-break | Via resolution |
| `outing_confirmed` | Confirm path | Via resolution / notifier |
| `outing_cancelled` | Creator cancellation | Via cancel transition |

Exact recipient sets are coded in `outing-notifier.ts` / resolution helpers — verify there when changing fan-out.

## In-app notification types

The inbox returns the existing display categories and event aliases, including `outing`, `group`, `chat`, `vote`, `invitation` and `system`. The API derives `is_read` from `notifications.read_at`.

## Push and inbox destinations

FCM sends data-only Android messages to notificationVersion=2 registrations, while legacy Android registrations retain redacted OS-visible delivery; APNs keeps visible alerts for ordinary iOS pushes. The data carries `type`, `pushId`, `recipientUserId`, and the related `groupId`, `outingId`, and `messageId` when applicable. `notificationId` identifies the matching inbox row for mark-read. The worker derives routing metadata from outbox columns and the durable inbox event key, including for queued events written before this contract. The inbox API exposes the specific `eventType` and optional chat `messageId` alongside its existing display category.

| Event | Destination |
|-------|-------------|
| `group_created`, `group_updated` | Group Details, subject to membership |
| `group_invite`, generic group invitation | Invitations with the matching group invitation first when available |
| `outing_invite`, generic outing invitation | Invitations with specific authorized outing card → existing Outing Details decisions |
| `member_joined`, `member_left`, `membership_activated`, `group_invite_declined` | Group Details |
| `outing_invite_accepted`, `outing_invite_declined` | Outing Details for the creator |
| `smart_meetup_results` | The authorized group meetup session results |
| `meetup_location_requested` | Authorized starting-location setup |
| `departure_reminder`, `venue_reminder` | Outing Details |
| `outing_created`, `outing_updated`, `outing_reminder`, `outing_confirmed`, `outing_cancelled` | Outing Details |
| `chat_message` | Outing Chat with its regular history and message styling |
| `place_vote`, candidate changes and vote resolution | Place Voting section in Outing Details |
| `attendance_vote`, `attendance_changed` | Attendance section in Outing Details |
| General notification without a related resource | Notifications inbox |

Group creation, accepted membership, joins and departures, outing transitions, voting transitions and scheduled reminders have durable push producers. Individual votes do not notify. Group updates retain navigation support. Registered verified group invitees receive pending-invitation pushes. Older delivered pushes may lack the inbox or exact message ID.

## Flutter handling

| Mode | Tap source |
|------|------------|
| Foreground | Local notification response |
| Background | Firebase open stream or local notification response |
| Terminated | Firebase initial message or local notification launch details |
| In-app inbox | Selected notification row |

The client holds taps until the authenticated shell is mounted. It checks the intended recipient when present, deduplicates push opens using the event ID, inbox notification ID or transport ID in that order, and pushes onto the existing route stack. It marks the selected inbox item read and validates the destination through the authenticated API. Deleted and inaccessible content shows localized feedback on the current screen. Chat and mention notifications open the existing chat and fetch/focus/highlight the referenced authorized nondeleted message; inaccessible messages show localized feedback. This supersedes the earlier ordinary-chat-only tap policy.

## Android notification icons

Android small icons trace the project's **Yalla 5roga City Adventure Logo** in white on a transparent 24 dp vector. The activity badge sits at the lower right. Android supplies the tint, and Samsung One UI can show the launcher artwork in the shade when **Show app icon in notifications** is enabled.

| Drawable | Event or operation |
|---|---|
| `ic_notification` | General and unknown events, group creation and updates, legacy FCM notifications |
| `ic_notification_alert` | Important alerts, outing cancellations, Smart Meetup starting-location requests |
| `ic_notification_message` | Chat messages, mentions, chat updates and chat summaries |
| `ic_notification_invitation` | Pending group and outing invitations |
| `ic_notification_outing` | Outing creation, updates and confirmation, attendance changes, Smart Meetup results |
| `ic_notification_voting` | Voting sessions, closures, results and tie breaks |
| `ic_notification_reminder` | Outing, venue, arrival, voting deadline and departure reminders |
| `ic_notification_download` | Transferring or resuming a catalog archive |
| `ic_notification_sync` | Verifying, installing, indexing or applying catalog updates |
| `ic_notification_paused` | Paused catalog transfers and transfers waiting for connectivity |
| `ic_notification_completed` | Invitation acceptances and committed catalog installations |
| `ic_notification_error` | Invitation declines and failed catalog or notification actions |

FCM data-only Android deliveries use the same renderer in the foreground and in the Firebase background callback when Android permits it. The app requests the current authorized payload before display, deduplicates by event and notification ID, and groups related cards by conversation or by resource and category. Arabic and English native copy follows the app language, and chat text retains the sender's original language. Legacy registrations keep the generic small-icon fallback. Android notification permissions and category preferences still apply. The app has no per-group notification mute setting.

Group invitation declines notify the inviter. Outing invitation decisions notify the creator. A resolved invitation dismisses the invitee's pending system notification. Ready group Smart Meetup results use the shared outbox and recheck the recipient's current membership, Meetup settings and result version before delivery. Routine Smart Meetup invalidations continue over Socket.IO.

## Discover catalog progress

The public catalog coordinator feeds both the Discover loading state and local system notifications. The catalog has one notification identifier per platform. Android shows progress for full archives and published CDN delta chains. Version checks, compact API-feed changes, map resources and images stay silent. The native actions use the same persistent download checkpoint as the Discover controls. Catalog initialization can continue when notification permission is absent or denied.

On Android, **Offline Data & Catalog Updates** uses state-specific small icons, measured percent and byte counts during transfer, and an indeterminate bar during installation. A paused transfer retains the checkpoint percent. An active archive transfer can use an Android `dataSync` foreground service started while the app is visible. The service retains the existing Flutter engine while the activity is away and releases it when the operation finishes. Pause can reach that engine through a private receiver. Open, Resume and Retry enter the app through direct activity pending intents. OS expiry releases the service and keeps the last durable catalog checkpoint available to the next permitted launch. Force-stop prevents further execution until the app is opened again. [Android foreground service types](https://developer.android.com/develop/background-work/services/fgs/service-types) · [Service timeouts](https://developer.android.com/develop/background-work/services/fgs/timeout) · [Notification permission](https://developer.android.com/develop/ui/views/notifications/notification-permission)

On iOS, a background `URLSession` uses one persistent session identifier and associates each transfer with its artifact identity and requested byte range. The native app stores a completed response in application support before returning to the OS. Flutter verifies it through the same archive pipeline as other platforms. Relaunch can reattach an existing task or read its staged response. A manual pause saves URLSession resume data when iOS supplies it. A force-quit cancels daemon transfers and prevents automatic relaunch. The application recovers saved bodies, supported resume data and Dart checkpoints on the next open. Bytes held only by an interrupted native task are subject to OS retention. [Apple background downloads](https://developer.apple.com/documentation/foundation/downloading-files-in-the-background) · [Session termination behavior](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/background(withidentifier:))

iOS shows local start, action and outcome notices when permission is available. The system notice does not have a continuous progress bar. Live Activities would require a WidgetKit extension and lifecycle testing on supported iOS devices. In-app progress remains the continuous view. Verification and installation can request a bounded UIKit background assertion. Discover only reports readiness after SQLite activation. [Apple Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) · [UIKit background assertions](https://developer.apple.com/documentation/uikit/extending-your-app-s-background-execution-time)

## Idempotency

- `notifications.event_key` unique
- `notification_events.event_key` unique
- Retries reuse event keys. Outing fan-out batches inbox and push outbox writes in one transaction so both records are persisted together.

## WhatsApp configuration

Organizers can attest consent on the invitation request. An organizer's attestation alone cannot authorize automatic V2 delivery. Automatic WhatsApp delivery requires an active registered recipient, a matching verified phone, and that recipient's stored channel consent. Group invitations persist independently of delivery. Special-event invitations can return click-to-chat links for opted-in phones.

Set `WHATSAPP_PROVIDER=meta`, `WHATSAPP_ACCESS_TOKEN`, and `WHATSAPP_PHONE_NUMBER_ID` for automatic delivery. Configure approved templates with `WHATSAPP_INVITE_TEMPLATE` and `WHATSAPP_SPECIAL_EVENT_TEMPLATE` and set `WHATSAPP_INVITE_TEMPLATE_LANG` to the approved language. The special-event template must have five body parameters in order: event title, Cairo date/time, venue, Google Calendar URL, and optional try-the-app URL. The fixed template copy must say guests can attend without the app. Set `APP_DOWNLOAD_URL` to the public try-the-app page. Meta requires recipient opt-in before outbound messages. The app records the organizer’s confirmation before queueing. [WhatsApp Business Messaging Policy](https://business.whatsapp.com/policy)

Without a configured Meta sender, group associations remain pending and the group API does not queue a send. The disabled sender never reports a successful WhatsApp submission. Group events deduplicate on `group_invite:<invitationId>`. A Meta success needs a provider message ID. The outbox’s sent status represents provider acceptance. Rate limits and service failures retry with bounded backoff. A rejected template or missing consent is terminal. Special-event invites retain their separate click-to-chat flow. Live delivery needs a Meta business account, API token, sending number ID, an approved group template and recipient consent.

## Failure handling

- `attempts` / `max_attempts` / `next_attempt_at` / `last_error`
- A claim moves an event to `processing`. Success records `sent`. Retryable errors record `failed` and reschedule the event. Exhausted or permanent failures become `dead`, and expired events can become `cancelled`.
- Push dispatch records a skip when there are zero registered device tokens or the event has become irrelevant. A skip finalizes the outbox event without asserting device delivery.

## Preferences

`GET/PATCH /api/notifications/preferences` reads and updates independent push, chat, mention, group, outing, voting, reminder and lock-screen controls in `user_notification_preferences`. Device registration maps the wire field `notificationVersion` to `user_fcm_tokens.renderer_version`. Workers recheck current authorization and preferences before delivery.

## Personalized departure reminders

The signed-in participant opts in through `/api/users/me/departure-reminder-preferences` and requests scheduling through `/api/outings/{outingId}/my-departure-reminder`. A confirmed, future outing, a Going RSVP, push permissions and context-specific routing consent are required. The backend calculates a private estimate, applies the preparation buffer, and stores a reminder bound to the current outing and location inputs. The due worker rechecks eligibility and input versions before it writes an inbox item and push. Changed inputs make the prior reminder stale. The API returns the location label, mode, journey duration and send time to the requester.

## Planned vs implemented

| Concern | State |
|---------|-------|
| Outbox schema + worker | Implemented |
| PushChannel using Admin FCM | Implemented in code |
| WhatsApp invitation channel | Implemented when config present |
| Device E2E push proof | **NOT RUN** |
| Development backend notification audit | Real Firebase identity and Neon data verified for older-message lookup, ownership, deletion, and push payload construction with the FCM send intercepted. |
| Invitation-accepted dedicated UX event | Partial / policy-dependent |

## Related

- [`PRODUCT_SCENARIOS.md`](PRODUCT_SCENARIOS.md) §14
- [`SYSTEM_DESIGN.md`](SYSTEM_DESIGN.md)
- [`API_CONTRACTS.md`](API_CONTRACTS.md)


## Mention notification handling — 2026-11-11

Stable-ID mentions reuse `chat_message`, type `chat`, and the regular outing-chat destination. Current system pushes show sender/outing context and canonical message text, with a higher-priority direct-mention channel when preferences allow. Repeated tokens and concurrent REST retries share the existing durable message/recipient event key and unique outbox key. The sender is excluded from both recipient sets. A retry after chat closure can acknowledge an already committed message; the message and notification rows already committed together. Delivery workers and real device push were not exercised in this task. Inbox producers and mark-read endpoints publish targeted Socket.IO invalidations after persistence.

## Cancellation and inbox corrections — 2026-11-13

Creator cancellation uses `notifyOutingParticipants` with the supported `outing_cancelled` event. Inbox rows include outing/group IDs and the body identifies the outing title; the outbox payload contains title, type and both navigation identifiers. The stable `outing_cancelled:<outingId>:owner:<recipientUid>` key (and corresponding outbox key) deduplicates repeated/mixed cancellation paths. The existing controller publishes the scoped outing invalidation; inbox invalidations refresh affected recipients. Physical FCM/Socket.IO delivery was not exercised in this task.

The inbox always pages newest-first by created_at and unique ID, default 20/max 100. Opaque cursors are ownership checked and database-native cursor traversal preserves database timestamp precision. The data array stays compatible, next_cursor remains an alias, and pagination.nextCursor is canonical metadata. Flutter follows pages for its existing complete feed and unread count. eventType documentation uses supported Prisma notification events plus existing inbox routing aliases; no new event enum or chat media endpoint was added.

Outing invitations and group invitations are routed separately, including legacy generic invitation payloads carrying an outing ID. Explicit notification actions use the appropriate existing endpoints and check the returned persisted decision before reporting success; opening a notification never accepts it.

## Phase 4 special-event occasions — 2026-11-14

Birthday, Wedding, Celebration and Other share the existing special-event invitation payload (title/time/venue/calendar/app links). Optional group association does not disable opted-in phone invitations or app-member invitations. Existing notification participant resolution includes current group members and invited app members without adding a new transport or wire event. Phone normalization/deduplication, creator-scoped request-key retries and transactional WhatsApp outbox/manual-link fallback remain. Verification runs without delivery workers; physical WhatsApp/FCM delivery is not claimed.


## Phase 5 inbox and native actions — 2026-11-14

The inbox uses All/Unread choice chips, unread count, shared NotificationCard with localized event-category title, body, avatar/event icon, relative timestamp and unread surface/dot. Provider errors have explicit retry; cached items can remain visible. Existing producers and event aliases are preserved; destination support does not create missing producers.

The Android push implementation below supersedes the original Phase 5 foreground-only actions and push-UUID reply behavior. iOS retains its existing APNs category and AppDelegate bridge; device verification is still outstanding.


## Android system notification delivery — 2026-11-14

- PostgreSQL is the notification, history and read-state authority. `notifications.data` stores routing and display metadata. V2 stores delivery preferences in `user_notification_preferences` and the device capability in `user_fcm_tokens.renderer_version`, which defaults to 1. Updated clients send `notificationVersion=2`.
- `persistNotifications(tx, ...)` writes deterministic inbox/outbox IDs and unique event keys inside the business transaction. Chat insert, invitation link/decision, group create/removal, outing create/update/confirmation/cancellation, candidate reset, RSVP changes and verified arrivals enqueue atomically. FCM failures happen later and cannot roll back these writes.
- Existing Socket.IO inbox invalidations refresh the existing Provider. Only FCM renders OS alerts; socket/API delivery never independently posts a new system notification. Stable account-scoped notification IDs and bounded persisted event deduplication suppress FCM retries. API reconciliation updates or removes active OS notifications without recreating dismissed ones.
- `PushChannel` validates current access, current message text, invitation state, preferences and reminder relevance. Action-capable Android v2 registrations have no top-level FCM notification, allowing the background Dart handler to render actions. Version 1 registrations retain ordinary OS-visible pushes (redacted when lock-screen previews are disabled) until the client refreshes its capability. iOS retains APNs alert/category. Transport priority wakes Android for visible rendering; ordinary channels remain default importance and only opted-in direct mentions use high importance.
- The outbox worker claims with SKIP LOCKED, counts attempts on claim, recovers processing leases after five minutes, dead-letters exhausted attempts and applies 10s/30s/90s exponential retry capped at 15 minutes. Delivery logs keep successful token-row IDs, so partial multicast retries skip successful devices; multicast batches stay within 500 tokens. Only definitive invalid/unregistered token errors delete tokens, scoped to the still-owning account. Generic invalid-argument errors do not erase registrations. Shutdown drains in-flight work.

### Native display and actions

`LocalNotificationsService` creates chat, mentions, invitations, groups, outings, voting and reminder channels, uses mapped monochrome notification icons, timestamps, MessagingStyle, per-conversation and per-resource grouping/summaries and launcher-supported unread numbers. Android POST_NOTIFICATIONS is requested by existing FCM permission handling; denied display is skipped. Private lock-screen previews default to secret visibility. The installed native plugin uses explicit receiver/activity PendingIntents, immutable for ordinary actions and mutable only for RemoteInput; the action receiver is nonexported. Channel labels/actions follow saved Arabic/English preferences.

`NotificationActionDispatcher` is shared by foreground responses, cold-start handoff and the background response entry point. It stores drafts before HTTP, derives a stable UUID per submitted reply, binds every request to its recipient Firebase UID through existing Dio interceptors and only completes after backend acknowledgement. Up to five automatic recovery attempts use backoff; explicit Retry remains available, with seven-day/100-record bounds. Completed action records drop reply text. Logout/account changes clear account-specific actions, display metadata and existing caches; explicit logout best-effort unregisters/deletes the device token before signing out. Offline logout can leave a server registration until a later cleanup/reassignment, but stale account pushes/actions are rejected locally.

Reply uses POST `/api/outings/{outingId}/messages`; Mark as Read uses PATCH `/api/outings/{outingId}/chat/read`. Invitation decisions reuse POST `/api/invitations/{invitationId}/accept|decline`. Successful read updates both chat_reads and conversation inbox rows transactionally and sends a silent dismissal to the user's other devices. Edits/deletions update or tombstone the inbox, send silent control events and revalidate content before any new display. Silent controls are best effort; resume restores authoritative state.

### Events and reminders

Produced categories: group_created, group_invite, membership_activated, member_joined, member_left; outing_created, outing_updated, outing_cancelled, outing_confirmed, outing_invite; chat_message; voting_started, voting_closed, winner_selected, tie_break_selected; rsvp_opened, attendance_changed, arrival_changed; voting_deadline_approaching, outing_reminder, venue_reminder and arrival_reminder. Candidate changes retain outing_updated with a voting-section hint. Existing legacy event aliases still route.

The reminder scan is paged and row-locked. Stable keys include the actual deadline or schedule, preventing duplicate sends on worker restarts. One-hour windows are phrased “within 1 hour”; no expired deadline reminder, cancelled/past reminder or already-verified arrival reminder is delivered. Arrival uses a confirmed pinned venue and the existing attendance time window, and routes to GPS verification rather than marking presence. No separate RSVP deadline exists in this product/schema, so its conditional reminder is not scheduled. Confirmed venues remain immutable.

Every visible payload contains notificationId, eventId, notificationType, actionType, createdAt and applicable group/outing/invitation/message IDs. The authenticated no-store GET `/api/notifications/{id}/system-payload` resolves current authorized display content. Failed online validation produces no private offline preview. Taps wait for authenticated shell/restore synchronization; repeated tap IDs are deduplicated and every destination revalidates access.

Evidence: [OpenAPI results](audit/ANDROID_PUSH_OPENAPI_RESULTS.json), [changed files and manual checks](audit/ANDROID_SYSTEM_PUSH.md). No Android/iOS app, emulator, device or UI automation was run. Platform background delivery, force-stop restrictions and action execution remain manual verification items. Platform references: [Firebase Flutter background delivery](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages), [Android grouped notifications](https://developer.android.com/develop/ui/views/notifications/group), [RemoteInput](https://developer.android.com/reference/android/app/RemoteInput).


## Settings push enablement — 2026-11-14

The existing Settings switch saves `pushEnabled` through the existing preferences PATCH to Neon. Client pending state updates immediately, prevents duplicate permission/save operations and rolls back failures; preference revisions prevent a prior feed refresh from overwriting a save. Enabling requests/checks OS permission and refreshes FCM registration; disabling needs no OS prompt. Startup handles notification permission before location and does not call Firebase permission handling after Not Now.

After a preference save, the existing system-display reconciliation persists account-keyed push enablement in SharedPreferencesAsync and cancels disabled alerts. Both incoming data-push handling and final native rendering check this key, including offline redacted fallback and in-flight rendering; logout removes it. Silent dismissal controls remain processable. Backend resolvePush still checks canonical Neon preferences before delivery. Inbox/history/realtime catch-up continue with push disabled. OS denial or platform restrictions can still prevent enabled notifications; native delivery is unverified in this task.


Notifications presentation refinement (2026-11-14): the existing mark-all mutation is exposed as a trailing done-all app-bar icon with English “mark all as read” and localized Arabic tooltips and a centered notification title, disabled while updating or with zero unread. The former body button is removed. Persistence, per-user authorization, native display reconciliation and All/Unread filtering remain unchanged. No notification trigger or delivery policy changes.


## Round-specific voting notifications — 2026-11-15

Tie closure creates one member waiting notification and a creator intervention notification (`action_required` for creator only), both using existing `voting_closed` routing and distinct durable per-round keys. Revote uses `voting_started` with its round key. Final venue retains winner/tie-break and outing-confirmed producers. All carry the outing deep link; voting notifications target its voting section. Retried transitions do not duplicate outbox entries. Push resolution suppresses stale round/tie prompts after newer rounds or confirmation; current membership/preferences still apply. Delivery failure does not undo an already committed transition. Real FCM delivery/native notification taps are unverified.


## Smart Meetup setup requests and personalized departure reminders

An explicit request writes a single recipient's inbox row and push outbox row together. The existing worker rechecks the request's expiry, both memberships, setup readiness and recipient notification preferences before FCM. Inbox and notification taps navigate to the same authenticated session starting-location editor. Request metadata contains identifiers and timestamps, with no starting coordinates.

The outbox also enforces a rolling recipient cooldown (360 minutes by default) and a per-sender 24-hour cap (five requests by default). The limits apply across groups and sessions. Configuration uses `LOCATION_REQUEST_COOLDOWN_MINUTES` and `LOCATION_REQUEST_DAILY_LIMIT`. Opening or refreshing a session only reads readiness.

Personalized departure reminders require a separate account opt-in. The existing general outing reminder scan and notification worker continue to deliver their current events. Personalized reminder scheduling and polling stay inactive until a backend travel estimate source and its due-time validation are integrated.


## Group activity badges

Group Card counters are derived from outing activity and participant read or view receipts. They use the same authenticated socket transport as the rest of the app. Chat receipts continue through the existing conversation-read flow. Outing detail and voting round views produce no notification rows or push deliveries.
