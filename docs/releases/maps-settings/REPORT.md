# Maps and Settings · Android 1.0.7 (9)

## Release scope

The [source inventory](CHANGES.md) compares the integrated code with GitHub main ee4c0b8a, the 1.0.5 (7) distribution baseline. The intermediate Settings build used 1.0.6 (8), so this build advances both counters. The integration branch is `integration/maps-settings-release`. The original development checkout started on 858246c2. The Settings index was based on ee4c0b8a. The atlas additions were selected separately, including their localized strings. My Route, group ownership changes, historical tests, local legal drafts and generated native registrants were excluded. No package changes were required.

### [Egyptian landmark atlas](../../MAP_DISCOVERY.md)

Discover, saved point selection, outing creation and Smart Meetup share the map surface. Native layers display shaded raster artwork, independent of store or venue clustering. The atlas includes 426 neighborhoods, 240 districts, 92 settlements, three localities and 27 governorates. All 42 new 100×100 PNGs decoded. All 40 public place IDs resolved in the production discoverable view. Fifteen additional references have no venue identity. The snapshot can drift. Check placement, overlapping sites and label collisions on native devices before making visual or FPS claims.

### [Settings and account support](../../SETTINGS.md)

Permissions replaces two direct shortcuts. Notification preferences and OS access remain independent. Ordinary invitation pushes respect the account invitation switch. The shell drops its batch permission prompt. About replaces developer-specific screens and links. The unused local SettingsProvider is removed. Name and image editing use the current session. Password edits, deletion and phone changes retain separate safeguards. The latest client proves both phone numbers. Feedback submission uses authenticated owner scope, idempotent retries and bounded screenshots. The final API removes self-service export from the earlier Oracle candidate. Support handles verified requests. See the [dependency and data-flow diagram](../../FLUTTER_ARCHITECTURE.md#landmark-and-settings-integration).

## Verification on December 28, 2026

| Area | Evidence |
|---|---|
| Flutter | PASS. 60 changed files formatted. Flutter analysis exited 0 with 67 informational notices. The 18-file regression run passed 102 cases. One optional NEARBY_FIXTURE case was skipped. Four initial comparisons lacked ignored goldens. The original Arabic and English light and dark phone-sheet fixtures were restored and passed. |
| Maps | PASS for atlas structure, aliases, anchor bounds, scale, zoom rules, search cancellation, details and selection tests. One host run measured cached search median 687 µs and p95 2,236 µs. These are host search measurements only. |
| Backend | PASS. TypeScript compiled 409 JavaScript files. Prisma validation and all 33 migrations passed locally. A first run lacked Egypt seed data. After loading database/03_seed_reference_data.sql, all 13 cases passed across saved locations and feedback, WhatsApp, auth, notification sync, routing and Smart Meetup discovery Swagger tests. No separate backend lint script exists. |
| Production baseline | PASS for Nginx syntax, TLS, polling handshake, anonymous 401, deep health, 33 completed migrations, active feedback cleanup trigger, no orphan feedback rows and expected app grants. PostgreSQL 18.7 and PostGIS 3.6.4. Applied checksums for four older migrations matched the original checkout with historical line endings. All 33 running image migrations matched integrated SQL after CR normalization. No migration or atlas data write required. |
| Routing | PASS. Unchanged Valhalla 3.9.3, egypt-phase53-verification. From the API container, route, time-distance matrix and isochrone each returned HTTP 200. No graph, profile or routing changes. |
| Gaps | SKIPPED native rendering and performance, real OTP, authenticated production mutations, camera, actual push and device grant transitions. No emulator or device was launched. Public Swagger is unavailable, so contracts were checked on the isolated API. Play publication and legal approval are outside this release. |

## Deployment and rollback

The initial green backend f9f1229748d4 had eight differing JavaScript files after line-ending normalization. It served the previous export and password-based phone flow. Only the API needs replacement. Verify the backup, retain the old image, switch through the existing blue-green controller, compare all compiled modules and probe HTTPS and sockets. On failure restore the previous backend with the controller's backend recovery action and repeat probes. Preserve the additive feedback table, all volumes and the active Egypt graph. For client rollback restore the prior binary revisions on the same three Drive IDs. Do not roll back the API while clients depend on the dual proof flow without coordinating client recovery.

Generated Graphify data stays local. The configured allowlist covers Flutter and backend source plus selected architecture Markdown. Prisma and infrastructure are documented through those architecture references. The generated graph does not parse raw SQL or Docker runtime state.

## Production result · December 28, 2026

**PASS** for deployment and distribution. Tag `v1.0.7` points to source commit `b2174f4d1ac45c3410503c560d82d8b491ba50b5`. Later release records are documentation only. See the [machine-readable manifest](RELEASE_MANIFEST.json) for image digests, source tree, release artifacts, original hashes and Drive identifiers.

- The existing AMD64 host had 70 GiB available on the root filesystem and about 8.7 GiB available RAM before promotion. The pre-change database dump passed SHA-256 and archive listing checks with 2,045 entries. There was no production restore or migration.
- Built the Dockerfile backend target from a scoped Git archive. The blue-green switch moved traffic to blue. All 409 compiled JS modules and 33 migration SQL files matched local normalized hashes before and after promotion. Nginx configuration, HTTPS root, deep probes, polling and websocket transport passed. The anonymous socket received UNAUTHORIZED. Anonymous profile, feedback and WhatsApp requests received 401. The export handler was absent in the container. Anonymous 401 alone cannot establish handler removal. No fatal/error matches in the sampled post-switch logs.
- Valhalla and database containers retained uptime. The new backend reached all three routing operations. The sample Cairo route returned 128.783 seconds, matrix 128 seconds and isochrone one feature. Ninety-one further isolated backend cases passed, bringing the two successful runs to 104 tests. Cases covered privacy, resource authorization, notifications, realtime and WhatsApp.
- The previous API is retained under `yalla5roga-backend:before-b2174f4d`. For rollback, check the recovery image against the previous digest in the manifest, then use `sudo /opt/yalla5roga/control rollback backend recover` on the host. Repeat TLS, WebSocket, hash, deep health and authorization probes. Do not remove feedback data. A rollback would lose the new current-phone proof path and restore the previous export operation.
- The 1,175-file graph was regenerated in the isolated checkout and refreshed on main with `graphify update .`. The source graph identifies b2174f4d and has 18,032 nodes, 32,825 edges and 398 communities. LandmarkLayer, DiscoveryAtlas, SettingsPage, FeedbackPage, SupportProvider, SettingsUseCases and both SettingsRepository implementations were present. The old SettingsProvider and AboutDeveloperPage were absent. Two existing barrel or forwarding files yielded no symbols. Generated output remains ignored.
- The Android build started on clean main. Flutter regenerated seven desktop registrants with LF endings and post-build metadata flagged a dirty tree. Byte comparison after CRLF normalization and git diff found no content changes. Restoring checkout line endings produced the same Flutter source fingerprint as the build. The build emitted dependency warnings and intermediate ELF warnings. Packaged libapp.so lacked debug_info and debug_line sections. No runtime source edits followed the build.

## Distribution

[Invitation folder](https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W) matches the server and Flutter download configuration. In-place updates preserved the 1.0.5 names on Drive for link continuity. Each file contains 1.0.7 (9). Each package passed ZIP integrity, signer match to its 1.0.5 predecessor, package identity, single ABI, actual endpoint, bilingual landmark strings, proof and feedback markers, and byte comparison of the atlas assets. Google reported the same sizes and SHA-256 values, with owner and anyone-with-link reader permissions unchanged. All three anonymous view links and the folder returned 200. The AAB was untouched.

| File on Drive | Android code | Bytes | SHA-256 |
|---|---:|---:|---|
| [Yalla5roga-v1.0.5-x86_64.apk](https://drive.google.com/file/d/1PJStBYmNUqsqE6_i013-Szdu3zOPQnWl/view?usp=drivesdk) | 4009 | 53256411 | `144298d6a436c7d16622d12333c8ec90582f8f8e5a3b38f4df9b65ce1c5c6fc2` |
| [Yalla5roga-v1.0.5-armeabi-v7a.apk](https://drive.google.com/file/d/1oAMwfyjjlwTKdTIQ-QMB5CcC59ZR23Jm/view?usp=drivesdk) | 1009 | 43989967 | `4e908d373e847a6118a480981dbc5860dbb90fca9535f9450e2de75abf0707fd` |
| [Yalla5roga-v1.0.5-arm64-v8a.apk](https://drive.google.com/file/d/1r9LNRtlkiM_rpcy2_HDhlowlunHD-8IB/view?usp=drivesdk) | 2009 | 50682723 | `d085fceebe339bc422dbc1585e967ae9d680963184ecf6c8af750622a428230b` |

## Source preservation

The original development checkout remains detached at 858246c2 with its 224 status entries and matching tracked diff. The detached 1.0.6 index retains its original staged work. The 1.0.5 and WhatsApp worktrees also contain local-only QA or configuration files. The original stash remains. A complete private pre-cleanup Git bundle was verified by a fresh mirror clone and full fsck. It preserves the five historical branch tips without merging pre-cleanup histories. Four historical tips matched corresponding runtime snapshots. The geographical restructuring branch contains additional catalog work. The two GitHub review and WhatsApp tips are ancestors of the release.
