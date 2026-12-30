# Task Record: Voice Notes Reliability, Swipe-to-Reply & Group Delivery/Read Receipts

- **Task ID**: `chat-voice-swipe-receipts`
- **Owner**: AI Agent (Antigravity)
- **Branch / Base**: `feature/chat-voice-swipe-receipts` from `main` (`bf33895a`)
- **Worktree**: `D:\Work space\My projects\Yalla5roga\.chat-voice-swipe-receipts`
- **Commit / Merge / Push Status**: Pending user approval (uncommitted working tree on dedicated branch; do NOT commit/merge/push without approval)

## 1. Root Cause of Voice Notes Failure

### Primary Root Causes (Production Voice Note Failures)
1. **PostgreSQL trigger `v2_check_outing_activity()` rejected every voice insert (`ERROR: Message has no text`, ERRCODE `23514`)** — discovered in live Oracle Cloud PostgreSQL logs (`yalla5roga-production-postgres-1`). When `20261230000000_chat_voice_messages` made `chat_messages.text` nullable and added `message_type = 'voice'`, it did not update `v2_check_outing_activity()` (last written in `20261212000200_account_erasure_shared_content`). Every voice message insert (`message_type = 'voice'`, `text = NULL`) failed with `PrismaClientUnknownRequestError` (HTTP `500`), while `ChatSendQueue` retried it indefinitely. Fixed in `backend/prisma/migrations/20261231120000_chat_replies_and_receipts/migration.sql` (also clears `audio_media_id`, `audio_duration_ms`, `audio_waveform` on soft-delete and account erasure) and registered in `requiredV2Migrations` (`backend/src/config/database.ts`).
2. **AWS SDK v3 R2 presigned PUT checksum bug** — `backend/src/services/media/r2-storage.adapter.ts` constructed AWS SDK v3 `S3Client` (`@aws-sdk/client-s3@^3.1166.0`) without setting `requestChecksumCalculation: "WHEN_REQUIRED"` and `responseChecksumValidation: "WHEN_REQUIRED"`.
Because AWS SDK v3.729+ enables default CRC32 checksum calculation on `PutObjectCommand`, `getSignedUrl()` appended:
`x-amz-checksum-crc32=AAAAAA==&x-amz-sdk-checksum-algorithm=CRC32`
(the CRC32 of an **empty payload**) to every presigned PUT URL. When the Flutter client uploaded real non-empty `.m4a` bytes to Cloudflare R2, R2 rejected the upload with HTTP 400 (checksum mismatch), which surfaced in chat as a generic `"Message could not be sent"`.

Verified via live Node presigned-URL check:
- Before fix: query string contained `x-amz-checksum-crc32=AAAAAA%3D%3D&x-amz-sdk-checksum-algorithm=CRC32`.
- After fix: both parameters are omitted; `X-Amz-SignedHeaders=content-length%3Bcontent-type%3Bhost`.

### Secondary Bugs Identified & Fixed
1. **Dio implicit content-type interceptor** (`media_upload_service.dart`): `_storageDio` kept `ImplyContentTypeInterceptor`, which warned/interfered with raw `Uint8List` uploads. Now removed and `contentType: mimeType` is passed explicitly alongside `Content-Length`.
2. **401 token expiry on media upload/confirm** (`media_upload_service.dart`): `AuthInterceptor` refreshes the Firebase token on 401 for non-GET requests without replaying the write. `MediaUploadService` now retries `upload-url` and `confirm` exactly once after a 401 so a refreshed session completes transparently.
3. **Premature orphan deletion on transient confirm errors** (`media_upload_service.dart`): transient timeout/5xx/network failures during `confirmUpload` no longer immediately delete the staged asset.
4. **Concurrent foreground + queue upload race** (`outing_chat_repository_impl.dart`, `chat_send_queue.dart`): added in-flight tracking (`markVoiceSendActive` / `markVoiceSendInactive`) and `shouldSkip` in `ChatSendQueue.flush` so the background queue never re-uploads a voice note currently uploading in `OutingChatProvider`.
5. **Production retry bypass** (`outing_chat_provider.dart`): `retryMessage()` previously skipped `sendVoiceMessage()` whenever `onQueued != null` (production wiring!). Voice retries now always route through `sendVoiceMessage()`, immediately set `pending` UI state, preserve `localAudioPath` and any already-uploaded `mediaId`, reuse `clientMessageId`, and surface exact `ChatMessageFailureReason`.
6. **Generic error reporting** (`chat_message.dart`, `message_bubble.dart`, `l10n.dart`): introduced structured `ChatMessageFailureReason` (13 distinguishable codes) and localized EN/AR labels instead of collapsing all failures into `"Message could not be sent"`.
7. **Fabricated waveform peaks** (`chat_voice_recorder.dart`, `outing_chat_voice_bubble.dart`): removed fake jagged fallback bars (`22 + ((i * 19 + 7) % 52)` and `_fallbackBars`). Real readings are sampled immediately and every 80ms; empty waveforms render a flat progress track.
8. **Missing recorder header/flush verification** (`chat_voice_recorder.dart`): added brief flush wait (`_waitForFlushedFileSize`) and `hasValidAudioHeader(..., 'audio/mp4')` validation before accepting a recorded file.
9. **Temp file lifecycle & cache seeding** (`chat_voice_audio_cache.dart`, `outing_chat_provider.dart`, `outing_chat_repository_impl.dart`): added `putLocalFile()` to atomically copy verified recordings into the account-scoped cache upon persistence, then delete only raw `yalla_voice_*.m4a` temp files. Local recordings are never deleted when an upload fails.
10. **Traceable diagnostics** (`chat_voice_diagnostics.dart`, `media.service.ts`, `send-message.usecase.ts`, `chat.gateway.ts`): added safe structured logs keyed by `traceId`/`clientMessageId`, `mediaId`, `messageId`, `outingId`, `durationMs`, `fileBytes`, and `errorCode` — never logging tokens, presigned query strings, credentials, or audio bytes.
11. **Missing `traceId` on initial uploads** (`outing_chat_provider.dart`): moved `clientMessageId` generation before the `uploader` closure so `upload_put` logs correlate with the send lifecycle on both first attempts and retries.

## 2. Swipe-to-Reply Implementation Details

- **Mandatory physical screen directions** (`swipe_to_reply_wrapper.dart`, never flipped in RTL):
  - Own messages (`mine == true`): swipe **LEFT** (`dx < 0`) → Reply. Swipe RIGHT is blocked.
  - Other participants' messages (`mine == false`): swipe **RIGHT** (`dx > 0`) → Reply. Swipe LEFT is blocked.
- Works across **all** supported `ChatMessageType` values (`text`, `voice`, `image`, `video`).
- Uses `GestureDetector` horizontal drag callbacks so vertical `ListView` scrolling is unaffected.
- Configurable `swipeThreshold` (`56.0`) and `maxDragExtent` (`72.0`), animated spring-back reset (`220ms`, `Curves.easeOutCubic`), single light haptic on threshold crossing, and single-fire guard per gesture.
- **Reply preview** (`outing_chat_composer.dart`): displays above both the text input bar and `OutingChatVoiceRecorderBar`, showing sender name, shortened text preview (decoded mentions), mic icon + duration for voice notes, photo/video labels, and an X cancel button.
- **Quoted bubble rendering** (`message_bubble.dart`): visually distinct translucent block with accent bar, sender name, content preview, graceful deleted original state (`is_deleted: true`), and tap-to-jump + highlight (`AppColors.warmGold`, ~1.6s) loading via `focusMessage()` if outside the loaded window.
- **Accessibility**: long-press message options menu also offers `"Reply"`.

## 3. Group Delivery & Read Receipts (3-State System)

### Database Schema & Additive Migration
File: `backend/prisma/migrations/20261231120000_chat_replies_and_receipts/migration.sql`
- `chat_messages.reply_to_message_id UUID NULL` with FK `chat_messages_reply_to_fkey` → `chat_messages(id) ON DELETE SET NULL` and index `chat_messages_outing_id_reply_to_message_id_idx` (`(outing_id, reply_to_message_id)`). Same-outing reply integrity is enforced transactionally in `ChatDatasource.createMessage`.
- `chat_message_receipts` table:
  - Composite PK `(message_id, recipient_id)` (prevents duplicate receipts at DB level).
  - `delivered_at TIMESTAMPTZ(6) NULL`, `read_at TIMESTAMPTZ(6) NULL`, `created_at`, `updated_at`.
  - Check constraint `CHECK (read_at IS NULL OR delivered_at IS NOT NULL)`.
  - FKs to `chat_messages(outing_id, id)` and `outing_participants(outing_id, user_id)` (`ON DELETE CASCADE`).
  - Indexes: `(outing_id, recipient_id, delivered_at)`, `(outing_id, recipient_id, read_at)`, `(outing_id, message_id)`.
- Backward compatibility: legacy messages with 0 receipt rows default safely to `"sent"`.

### Status Lifecycle & Visual Indicators
- Strict monotonic lifecycle: `PENDING → SENT → DELIVERED → READ` (plus separate `FAILED` with working Retry).
- **Sender excluded** from recipient counts (`audience.filter(id => id !== sender_id)`).
- **SENT**: single neutral/light check (`Icons.check`, `Colors.white` 80% alpha) — only after backend DB persistence.
- **DELIVERED**: single green check (`Icons.check`, `AppColors.emeraldMint`) — only after **every** eligible recipient acknowledges receipt.
- **READ**: double accent check (`Icons.done_all`, `AppColors.skyTeal`) — only after **every** eligible recipient acknowledges viewing the message in the foreground viewport.
- Tapping a persisted outgoing status indicator opens a compact Message Info bottom sheet (`Read by` / `Delivered to` / `Pending` with timestamps).

### Performance Design
- Single batched `queryReceiptStats` SQL query per history fetch/ack batch (no N+1 per-message queries).
- Client-side debounced batching (`150ms` delivered, `250ms` read) with per-outing deduplication sets so duplicate acknowledgments emit zero redundant socket events or DB updates.
- Monotonic merge guard in both `upsertOutingChatMessage` and `OutingChatProvider.applyStatusUpdates`.

## 4. API & Socket.IO Contract Changes

### REST Endpoints (registered in `route-policy.ts` under `"chat"` & OpenAPI `swagger.ts`)
- `POST /api/outings/:outingId/messages` — accepts optional `replyToMessageId`.
- `POST /api/outings/:outingId/messages/delivered` — batched idempotent delivery acknowledgment (`{ messageIds: uuid[] }`).
- `POST /api/outings/:outingId/messages/read` — batched idempotent read acknowledgment (`{ messageIds: uuid[] }`).
- `GET /api/outings/:outingId/messages/:messageId/receipts` — per-recipient receipt details.
- `PATCH /api/outings/:outingId/read` — also synchronizes `chat_message_receipts` through `through_message_id` and emits `outing:message_status`.

### Socket.IO Events
- `outing:send_voice` — accepts optional `replyToMessageId`.
- `outing:message_delivered` (ack) — `{ outingId, messageIds }` → `{ ok, updates }`.
- `outing:message_read` (ack) — `{ outingId, messageIds }` → `{ ok, updates }`.
- `outing:message_status` (broadcast) — `{ outing_id, updates }`.
- Rate limits in `eventBudget()`: `outing:message_delivered` and `outing:message_read` capped at 40 / 10s each; added to `known` monitoring events in `monitoring/socket.ts`.

## 5. Verification & Results

- Backend `prisma validate` (placeholder `DATABASE_URL`): **PASS** (0 warnings, exit 0).
- Backend `prisma generate`: **PASS** (exit 0, isolated worktree `node_modules`).
- Backend `tsc --noEmit`: **PASS** (exit 0).
- Backend tests (`node --import tsx --test tests/r2-presign-voice.test.ts tests/chat-voice-swipe-receipts.integration.test.ts`): **PASS** (3/3 — 3-user group E2E voice upload, Range 206 download, idempotent retry, reply metadata, deleted reply degradation, cross-outing reply rejection, monotonic 3-user delivery/read receipts, duplicate ack idempotency, unauthorized rejection, `eventBudget`).
- Flutter `dart format --output=none --set-exit-if-changed` (27 modified/new files): **PASS** (0 changed, exit 0).
- Flutter `flutter analyze --no-pub` (27 modified/new files): **PASS** (`No issues found!`, exit 0).
- Flutter `flutter test --no-pub test/features/chat/voice_notes_reliability_test.dart test/features/chat/swipe_to_reply_and_receipts_test.dart`: **PASS** (12/12, exit 0 — recorder waveform no-fake-peaks, `MediaUploadService` header validation + 401 retry + local file preservation, failure/retry reusing `clientMessageId` & `mediaId`, `retryMessage` with `onQueued` set + cache seeding + raw temp cleanup, delivery/read batching & dedupe, full Swipe-to-Reply directional matrix for text & voice + vertical scroll safety, reply preview & cancel, quoted message & deleted state, 3-state status indicators + monotonic guard).

## 6. Limitations & Unverified Paths

- **Physical Android device E2E test NOT executed**: `adb devices` reported no attached devices during this session, and no emulator was auto-launched per project policy.
- **Production DB migration NOT applied**: `20261231120000_chat_replies_and_receipts/migration.sql` is authored and validated against Prisma schema; apply via authorized deployment pipeline before deploying backend code that reads `reply_to_message_id` / `chat_message_receipts`.
- **Live Cloudflare R2 bucket upload/download probe NOT executed**: no production credentials were accessed or modified; fix was verified via AWS SDK v3 presigned URL inspection and automated unit tests.
- **Gitignored legacy test files**: several older test files exist only in `.maps-settings/src/` and are gitignored, so they were not present inside the clean worktree.
- `.env*` files, secrets, API keys, and production data were untouched.
