# Outing Chat Voice Notes — Architecture & Reliability

Voice notes are implemented end-to-end across Flutter, the Express API, Cloudflare R2 (or the local mock storage adapter in development), self-hosted PostgreSQL `18.7`, and Socket.IO. No additional database migration is required beyond `20261230000000_chat_voice_messages`.

## End-to-End Lifecycle

```mermaid
flowchart LR
    Rec["RecordChatVoiceRecorder (AAC/M4A 64 kbps)"] --> Up["MediaUploadService (magic-byte check + PUT)"]
    Up --> Intent["POST /api/media/upload-url (purpose=chat)"]
    Up --> Confirm["POST /api/media/:id/confirm (MediaService)"]
    Confirm --> Send["POST /api/outings/:outingId/messages or outing:send_voice"]
    Send --> DB["PostgreSQL chat_messages + media_assets"]
    Send --> RT["Socket.IO outing:message + inbox/group activity"]
    RT --> Cache["ChatVoiceAudioCache (50 MB / 100 files LRU)"]
    Cache --> Play["AudioPlayersChatVoicePlayer (cache-first + 401/403 refresh)"]
```

## Recording (Flutter)

- `RecordChatVoiceRecorder` (`flutter/lib/features/chat/data/services/chat_voice_recorder.dart`) captures mono AAC-LC M4A (`64 kbps`, `44.1 kHz`) into temporary files prefixed with `yalla_voice_`.
- Enforced bounds: `500 ms` minimum to `300,000 ms` (5 min) maximum duration; minimum file size `17` bytes (`minFileBytes`).
- Hardened state handling:
  - `_starting` re-entrancy guard prevents duplicate native recorder starts.
  - Monotonic `Stopwatch` tracks elapsed recording duration.
  - `_recorder.onStateChanged()` detects unexpected OS/call interruptions and triggers `VoiceRecordingError.interrupted`.
  - Structured `VoiceRecordingError` enum: `permissionDenied`, `permissionPermanentlyDenied`, `initFailed`, `tooShort`, `emptyFile`, `fileTooLarge`, `interrupted`.
  - `cleanupStaleTempFiles` removes orphaned temp recordings on startup/lifecycle cleanup.
- `OutingChatVoiceController` (`flutter/lib/features/chat/presentation/providers/outing_chat_voice_controller.dart`) coordinates session cancellation across async `start()` calls, emits `outing:recording` presence heartbeats every `3 s`, propagates `lastError`, and drives live waveform levels.
- `OutingChatPage` stops active playback before recording, navigating away, or backgrounding the app.

## Upload & Server Confirmation

- **Client pre-flight** (`flutter/lib/core/media/media_upload_service.dart`): verifies file existence, size limits, and local audio magic bytes before upload; exposes per-upload `onProgress` and `cancelToken` with audio-specific error and timeout messages.
- **Upload intent**: `POST /api/media/upload-url` with `purpose: "chat"`, `entity_id: outingId`, `mime_type`, and `file_size`.
- **Confirmation**: `POST /api/media/:id/confirm` (`backend/src/services/media/media.service.ts`):
  - Splits verification concurrency limits into **`2`** for images and **`16`** for lightweight chat audio validation so voice uploads never contend with image processing.
  - Normalizes storage `Content-Type` by stripping parameters (e.g., `; codecs=...`) and casing before comparing against the upload intent.
  - `backend/src/services/media/audio-validation.ts` enforces `audio/mp4`, `audio/m4a`, `audio/aac`, `audio/mpeg`, `audio/ogg`, `audio/webm`, `MAX_CHAT_AUDIO_BYTES` (`5 MB`), duration `500..300000 ms`, and magic-byte sniffing (`ftyp`, ADTS, ID3/MP3 sync, `OggS`, WebM EBML).
- **Development mock storage** (`backend/src/routes/media/index.ts`): `PUT /api/media/mock-upload/:key` accepts `chatAudioMimeTypes`, and `GET /api/media/mock-download/:key` serves `Accept-Ranges: bytes`, `Content-Length`, and HTTP `206 Partial Content` responses (and `416` on invalid ranges). These routes disappear automatically when `provider === "r2"`.

## Message Persistence, Idempotency & Deletion

- **Create**: `POST /api/outings/:outingId/messages` or Socket.IO `outing:send_voice` calls `SendMessageUseCase` (`backend/src/usecases/chat/send-message.usecase.ts`) with `messageType: "voice"`, `audioMediaId`, `audioDurationMs`, optional `audioWaveform`, and `clientMessageId`.
- **Validation & idempotency**:
  - Defensively validates `audio_duration_ms` within `500..300000`.
  - `ChatDatasource` (`backend/src/datasources/chat/chat.datasource.ts`) blocks reusing an `audio_media_id` across distinct messages (different outing, sender, or `client_message_id` returns `409 Conflict`).
  - Redundant `data:changed` (`inbox`) and `emitGroupActivity` emits are suppressed on idempotent retries when the message already existed.
- **Edit / Delete**: `MutateMessageUseCase` (`backend/src/usecases/chat/mutate-message.usecase.ts`) checks `VOICE_MESSAGE_NOT_EDITABLE` before `MESSAGE_DELETED` so voice messages can never be edited.
- **Orphan cleanup**: Deleting a voice message checks whether any `chat_messages` row still references `audio_media_id`; if `0`, it transitions `media_assets` (`status = "ready"` → `"archived"`) so the cleanup job reaps detached objects. Deletion fires `emitGroupActivity` for both text and voice messages.

## Offline Retry Queue & Message Merge

- `ChatMessage` and `ChatMessageModel` persist `localAudioPath` so pending voice notes survive app restarts.
- `ChatSendQueue` and `OutingChatRepositoryImpl` add `enqueueVoiceMessage`, `updateQueuedVoiceMessage`, and `removeQueuedVoiceMessage`.
- `OutingChatRepositoryImpl.flushSends()` handles queued voice messages and reuses an already-uploaded `mediaId` instead of re-uploading bytes after a confirmation or send failure.
- `OutingChatProvider` removes the global per-outing `_sending[outingId]` gate so users can record and queue rapid consecutive voice notes, exposes per-message upload progress, compares voice fields in `_applyLiveMessage`, queues `forceRefresh` during in-flight loads, and enables `focusMessage` for voice notes.
- `outing_chat_message_merge.dart` prevents deleted voice tombstones from resurrecting, preserves `localAudioPath` during canonical server merges, and includes `messageType`/`audioDurationMs` in fallback deduplication.

## Account-Scoped Disk Cache

- `ChatVoiceAudioCache` (`flutter/lib/features/chat/data/services/chat_voice_audio_cache.dart`) stores downloaded private audio under `<temp>/yalla_voice_cache/<sanitized_uid>/<sanitized_assetId>.m4a`.
- Bounds: `50 MB` (`maxBytes`), `100` files (`maxFiles`), `10 MB` max single download (`_maxSingleFileBytes`), minimum valid size `17` bytes (`_minValidAudioBytes`).
- Streams directly to a temp file with atomic rename and `whenComplete` cleanup of `_inflight` deduplication entries (avoiding self-cycle deadlocks).
- Keyed by `(uid, mediaAssetId)` so rotating signed URLs never cause redundant downloads; `clearForAccount(uid)` wipes cached audio on logout/account switch.

## Playback & Signed URL Refresh

- `AudioPlayersChatVoicePlayer` (`flutter/lib/features/chat/data/services/chat_voice_player.dart`) ensures only one voice bubble plays at a time.
- Configures Android/iOS `AudioContext` focus, guards async starts with a request generation counter, and clamps seeking to valid duration bounds.
- Resolves playback cache-first; on cache miss, calls `MediaUrlResolver.resolveFreshReference` (never relying on an expired cached signed GET URL) and retries once on HTTP `401`/`403` with `forceRefresh: true`.
- Reports `VoicePlaybackError` (`unavailable`, `networkFailed`, `playbackFailed`) to `OutingChatVoiceBubble` with retry affordances and localized EN/AR status strings (`micPermissionPermanentlyDenied`, `voiceRecordingFailed`, `voiceRecordingInterrupted`, `voicePlaybackFailed`, `voiceAudioUnavailable`, `voiceUploadingStatus`, `voiceVerifyingStatus`).

## Socket.IO Events & Reconnection

- `outing:recording` (`backend/src/realtime/chat.gateway.ts`): rate-limited (`20`/window in `socket-server.ts`), validates chat access/participation, auto-stops on `outing:leave`, `disconnect`, or `outing:send_voice`, and broadcasts server-derived `user_id` / `display_name`.
- `outing:send_voice` (`backend/src/realtime/chat.gateway.ts`): rate-limited (`15`/window), persists via `SendMessageUseCase` with idempotent `clientMessageId`.
- `OutingChatSocketClient.recover()` resets `_unavailable` and dead sockets; `_emitWithAck` fails fast on `disconnect`. `OutingChatProvider.recoverActiveChats()` always calls `socket.recover()`.

## Verification

- Backend: `tests/voice-notes.test.ts` + `tests/voice-notes-e2e.integration.test.ts` (real HTTP + Socket.IO 2-user simulation).
- Flutter: `test/features/chat/voice_notes_reliability_test.dart`, `test/outing_chat_message_merge_test.dart`, `test/chat_send_queue_test.dart`, `test/chat_typing_test.dart`, and `test/core/media/*`.
- Note: Automated 2-user HTTP + Socket.IO tests verify protocol semantics locally; live 2-device authenticated hardware acceptance requires two connected accounts/devices.
