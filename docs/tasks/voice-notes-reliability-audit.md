# Task Record: Voice Notes Reliability Audit & Hardening

- **Task ID**: `voice-notes-reliability-audit`
- **Owner**: AI Agent (Antigravity)
- **Branch / Base**: `feature/voice-notes-reliability` from `main` (`c8a5e3e2874e0b2b92a3ed8032c126dc81880465`)
- **Worktree**: `D:\Work space\My projects\Yalla5roga\.voice-notes-reliability`
- **Commit / Push Status**: Pending user approval (uncommitted working tree on dedicated branch)

## Objective

Perform a complete end-to-end audit of the Yalla5roga Voice Notes feature across Flutter, backend media storage, Neon/Prisma data layer, and Socket.IO real-time delivery; fix all confirmed defects; add unit, widget, and 2-user Socket.IO E2E integration tests; and verify without altering `.env*` files, credentials, or production data.

## Summary of Fixes

### Backend
- `backend/src/routes/media/index.ts`: Enabled chat audio MIME types on `PUT /api/media/mock-upload/:key` and added HTTP `Range` / `206` / `Accept-Ranges: bytes` / `Content-Length` support on `GET /api/media/mock-download/:key`.
- `backend/src/services/media/media.service.ts`: Separated concurrency limits (`2` for images, `16` for lightweight chat audio validation) and normalized MIME types by stripping parameters/casing during staging verification.
- `backend/src/usecases/chat/send-message.usecase.ts`: Added defensive `audio_duration_ms` bounds validation and guarded redundant `inbox` invalidation emits on idempotent retries.
- `backend/src/datasources/chat/chat.datasource.ts`: Blocked reuse of an `audio_media_id` across distinct messages within the same outing and archived detached `media_assets` rows (`updateMany` where `status = "ready"`) when voice messages are deleted so cleanup reaps orphaned objects.
- `backend/src/usecases/chat/mutate-message.usecase.ts`: Checked `VOICE_MESSAGE_NOT_EDITABLE` before `MESSAGE_DELETED` for voice messages and fired `emitGroupActivity` on voice message deletion.

### Flutter
- `flutter/lib/core/media/media_upload_service.dart`: Added pre-read existence/size checks, local audio magic-byte validation, per-upload `onProgress`/`cancelToken`, and audio-specific error/timeout messages.
- `flutter/lib/core/media/media_url_resolver.dart`: Added `resolveFreshReference` so private voice playback never uses an expired cached signed GET URL.
- `flutter/lib/features/chat/data/services/chat_voice_audio_cache.dart` (new): Account-scoped bounded LRU disk cache (`50 MB` / `100` files) with streaming bounded writes and safe `whenComplete` cleanup.
- `flutter/lib/features/chat/data/services/chat_voice_recorder.dart`: Added `VoiceRecordingError`, `_starting` guard, monotonic `Stopwatch`, `onStateChanged()` interruption handling, output file validation, and `cleanupStaleTempFiles`.
- `flutter/lib/features/chat/data/services/chat_voice_player.dart`: Added `VoicePlaybackError`, Android/iOS `AudioContext` focus config, request generation guard, cache-first playback with single 401/403 URL refresh retry, and clamped seeking.
- `flutter/lib/features/chat/presentation/providers/outing_chat_voice_controller.dart`: Added session cancellation guard for in-flight `start()`, `Stopwatch` elapsed timer, 3s recording presence heartbeat, interruption callback, and `lastError` propagation.
- `flutter/lib/features/chat/domain/entities/chat_message.dart` & `flutter/lib/features/chat/data/models/chat_message_model.dart`: Persisted/parsed `localAudioPath` for `ChatSendQueue` recovery across restarts.
- `flutter/lib/features/chat/domain/outing_chat_message_merge.dart`: Fixed voice tombstone resurrection guard, preserved `localAudioPath` on canonical server merges, and included `messageType`/`audioDurationMs` in fallback dedupe.
- `flutter/lib/features/chat/data/datasources/outing_chat_socket_client.dart`: Reset `_unavailable` and dead socket in `recover()`; failed `_emitWithAck` fast on `disconnect`.
- `flutter/lib/features/chat/domain/repositories/outing_chat_repository.dart` & `flutter/lib/features/chat/data/repositories/outing_chat_repository_impl.dart` & `flutter/lib/features/chat/data/datasources/chat_send_queue.dart`: Added voice branch to `flushSends()` reusing already-uploaded `mediaId`, plus queue enqueue/update/remove helpers and `mediaUploads` DI.
- `flutter/lib/features/chat/presentation/providers/outing_chat_provider.dart`: Enabled `focusMessage` for voice notes, compared voice fields in `_applyLiveMessage`, queued `forceRefresh` during in-flight loads, always invoked `socket.recover()` in `recoverActiveChats()`, removed blocking `_sending[outingId]` gate for rapid consecutive voice notes, persisted pending/uploaded/failed state to queue, and exposed per-message upload progress.
- `flutter/lib/features/chat/presentation/pages/outing_chat_page.dart`, `outing_chat_voice_bubble.dart`, `message_bubble.dart`, `outing_chat_message_list.dart`, `outing_chat_timeline.dart`, `l10n.dart`, `repository_factory.dart`, `app_dependencies.dart`: Stopped playback before recording/navigation/backgrounding, added EN/AR voice status/error strings, wired upload progress & playback error/retry UI, fixed idle waveform highlight, wired `ChatVoiceAudioCache` lifecycle & stale temp cleanup.

## Verification & Results

- Backend `tsc --noEmit`: PASS (exit 0).
- Backend `tests/voice-notes.test.ts` + `tests/voice-notes-e2e.integration.test.ts`: PASS (`7/7`; E2E latencies: `upload+confirm=49.1ms`, `socket_delivery=5.8ms`, `download=9.5ms`, `total=64.5ms`).
- Backend regression suite (7 existing chat/media/realtime test files run against worktree): PASS (`34/34`).
- Backend `scripts/validate-api-docs.ts`: FAIL on pre-existing unrelated OpenAPI tag (`POST /api/users/me/feedback has an unknown tag`).
- Flutter `dart format` + `flutter analyze` on changed files: PASS (`22` items checked via `flutter analyze --no-pub`: `No issues found!`; `app_dependencies.dart` has only 1 pre-existing `deprecated_member_use` info lint on `deleteToken` at line 306).
- Flutter `flutter build bundle --debug --no-pub`: PASS (exit 0, full app Dart kernel + asset bundle compilation).
- Flutter `flutter build apk --debug --no-pub`: **Not completed in isolated worktree** (Gradle stalled >7m30s; untracked `flutter/android/app/google-services.json` is absent in the fresh worktree and was not copied to avoid touching credentials/untracked secrets).
- Flutter `test/features/chat/voice_notes_reliability_test.dart`: PASS (`15/15`, including regression catch for a `Future` self-cycle deadlock in `ChatVoiceAudioCache.downloadAndCache`).
- Flutter regression suite (`outing_chat_message_merge_test`, `chat_send_queue_test`, `chat_mentions_test`, `outing_chat_sender_test`, `core/media/*`): PASS (38/38 from those suites; `chat_typing_test.dart` failed to compile due to its fake missing `OutingChatRepository.sendVoiceMessage` as well as the 3 new queue helper methods).
- Graphify `graphify update .` (from `$wt`): PASS (`18541 nodes, 33517 edges, 391 communities` rebuilt in `graphify-out`).
- Physical Android device `RKGYA00YY1W` (`SM_A566B`, Android 17 / SDK 37): read-only check verified `com.example.yalla_5roga` v1.0.8 (`2010`), `RECORD_AUDIO` granted, `95G` free storage.

## Limitations

- API/DB schema impact: **None** (no Prisma migrations required).
- Only one physical Android device (`RKGYA00YY1W`) was attached and no dual test account credentials were available, so live 2-device authenticated production voice note testing was not executed. Simulated 2-user HTTP + Socket.IO E2E tests are reported separately.
- `chat_typing_test.dart` (gitignored local test in `.maps-settings/src/flutter/test/`) requires updating its `_FakeChatRepository` stub to implement `sendVoiceMessage` and the 3 queue helper methods.
- `.env*` files, signing credentials, and production data were untouched.
