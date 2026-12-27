# WhatsApp automatic self-share follow-up · 27 December 2026

**Overall PARTIAL PASS.** The corrected visible number reached CONSUMED with a real confirmation. Production authentication, native BSUID delivery, signed self-share handling and mismatch rejection were observed. A complete, fresh, matching hidden-number signup through proof consumption is still required. The current results below supersede the historical sections. No arbitrary card, username, BSUID alone or manually typed number is accepted.

## Live deployment and retest · Oracle and V2342

| ID | Scenario and expected result | Observed evidence and resolution | Retest |
| --- | --- | --- | --- |
| P01 | Match the independent employee and app pins | The former guard compared two namespaces. After approval the canonical employee remains pinned separately from the sole app tester. The replacement passed Graph debugging, scoped user, app, tester and direct phone checks. The discarded prior token cannot be re-identified. | PASS |
| P02 | Accept only a non-expiring system user with the required scopes | Live SYSTEM_USER valid. Both expiry values were zero. Messaging for messages and management for asset checks. No token revocation or scheduled rotation. | PASS |
| P03 | Confirm portfolio, WABA, assigned phone, subscription and callback | Business Settings ownership checked. Graph v27.0 membership, connected phone, green quality, app subscription, messages callback and six approved templates on the inspected page. The user-initiated flow uses no template. | PASS |
| P04 | Protect private entry and survive a container replacement | Private Windows entry over SSH, encrypted pending candidate and validated activation. Host backend.env root group 1000 mode 0440, read-only mount, protected rollback directory 0700. New backend loaded active credential and both verification flags. Invitations remain disabled. | PASS |
| P05 | Hidden draft should trigger a native request | 12:12:48 UTC signup received with BSUID and no sender number. Permission denied, UNAVAILABLE and zero attempts. Credential validation alone was insufficient. Owner approved Everything on the linked Messaging asset only, including administration and payment visibility. Token scopes unchanged. | FAIL initially, see P06 |
| P06 | Native Arabic prompt should appear on the handset | 12:16:00 new signup, BSUID only, ACCEPTED and native Share Contact Info on V2342. A different draft was issued for this new session. | PASS |
| P07 | Process a real self-share securely | Initial in-window response was rejected. Repeating the native interaction after expiry revealed contact_request, both identifiers, no context ID and a vcard. The previous parser always rejected that field. No raw event was retained to prove every detail of the first rejection. | FAIL initially, see P08 |
| P08 | Recognize the signed native format but reject late proof | After the fix, a repeat from the same button recorded contact_without_context, contact_sender_both, contact_origin_request, contact_vcard_present, contact_card_consistent and contact_unbound once each. PostgreSQL remained EXPIRED, zero attempts and no proof. This does not demonstrate that the number matched the original user entry. | PASS |
| P09 | A newly visible, different number must fail safely | 12:28:24 fresh signup. The same chat now delivered both identifiers. PHONE_MISMATCH, one attempt, no proof, no additional contact prompt. Arabic mismatch visible on WhatsApp and Flutter on resume. Owner confirmed that the numbers differed. | PASS |
| P10 | Verify automatically in one active hidden session | The genuine hidden chat became visible after sharing. Need another fresh BSUID-only event and a matching, timely response followed by exactly one consumption. | BLOCKED |
| P11 | All backend dependencies remain available | Controller checks passed. Backend, PostgreSQL and Valhalla healthy. Private readiness, dependencies, metrics and WhatsApp returned 200. PostGIS 3.6.4. Firebase, workers and Socket.IO ready, FCM configured. Nginx valid, UFW active, root and password SSH off. At sample, backend used 115 MiB of 1.5 GiB. | PASS |
| P12 | Reject unauthenticated app operations | Public HTTPS returned 401 for creation, status, cancellation, groups, invitations, outings, notifications and places. No user records read or edited for these probes. | PASS |
| P13 | Preserve existing accounts and other services | No sign-out, data clearing, A56 changes or password submission. No full multi-provider login, push delivery or authenticated feature journeys on existing users. No host reboot or forced outage. | NOT TESTED |
| P14 | Detect credential and send failures | Active five-minute timer and local sanitized alerts. Fresh check after switching returned meta_validated true and no alarms. Temporary Graph failures back off. No external pager or automatic regeneration. | PASS |
| P15 | Rehearse the hotfix with synthetic Graph responses | TypeScript compiled, 38 local backend tests passed. Fresh isolated PostGIS migrations succeeded and all 42 backend tests passed without skips. Additional paired-sender cases include forwarded, absent envelope ID, conflicting identity, unrelated number, duplicates and multiple entries. | PASS |
| P16 | Verify client and guard behavior independently | 44 focused Flutter tests and 18 guard tests passed. Earlier matrix below documents coverage. Tests use fixtures, not live user accounts. | PASS |
| P17 | Corrected visible number should complete without a new prompt | 12:30:57 UTC Arabic signup. Real dual sender, one attempt, no prompt. VERIFIED seen at 12:31:19. Owner confirmed receiving success and returning to Flutter. At 12:31:42 PostgreSQL showed CONSUMED with both timestamps present. One verified and one consumed event on this release. | PASS |
| P18 | Synchronize through the existing authenticated polling API | After promotion, HTTP counters showed two successful challenge creations (201), 13 status reads (200), one cancellation (200) and seven callback responses (200), including non-message callbacks. These are aggregate counts. The proof transition in P17 confirms completion of phone verification. No claim about subsequent onboarding. | PASS |

The handset owner confirmed that the two numbers initially differed. That mismatch independently prevents success. The new visible-number challenge cannot demonstrate automatic completion from the previous contact event. No username-based identity inference was used.

### Changes and recovery

The production patch changed [webhook.ts](../../backend/src/services/whatsapp/webhook.ts) and its local ignored regression suite. See [verification rules and diagrams](../development/WHATSAPP.md#bsuid-and-contact-verification) and [Meta's published fields](https://developers.facebook.com/documentation/business-messaging/whatsapp/business-scoped-user-ids). Ignore vCard contents, enforce independent phone and BSUID agreement for vCard-bearing responses and use fixed diagnostic categories. The previous signed native request and state machine remain in use.

The controller replaced only the backend. The active blue image starts with `f22e4f405e62`. The deployed handler matched local SHA-256 `9cb45cc4b6411605f2ce2ba71817862fd82368455f7a3dfff5add887c1146a95`. No production database migration, Flutter edit, new APK, Drive change or invitation activation. Installed the existing signed arm64 1.0.2 build 2004 on the authorized V2342. No private chat or credential screen captures were retained.

For backend rollback, verify retained image `yalla5roga-backend:wa-native-769880f65513` against `sha256:1a07dd59ac004d76f42a027bbc07e79f29735c2fc68be0a55b3d1f810ac5605b`, retag it as `yalla5roga-backend:production-amd64` and run `sudo bash /opt/yalla5roga/deploy/vps/control update backend local`. This restores the stricter parser which rejects native vCards. For credential rollback use the protected pre-activation copy under `wa-rollback-ca08ec47487d` next to the environment. Merge only the credential and the two flags atomically, retain ownership and permissions and run the controller again. This disables automated sends. Recheck routing, readiness, private WhatsApp monitoring and live verification. Preserve current accounts and schema. Any permission rollback or obsolete token revocation needs separate approval. The host file is access-controlled, not encrypted at rest. Root remains trusted.

## Historical evidence before activation

The remaining sections capture earlier runs, image IDs, rollback targets, missing credentials and APK publication at that time. Use the results and recovery procedure above for the current release.

## System-user identity follow-up before private submission

The installed guard recorded `wrong_user` after the validity and app checks. It was configured to compare Graph user IDs to a canonical Business Settings ID. [Meta's mapping rules](https://developers.facebook.com/docs/business-management-apis/system-users/create-retrieve-update/) distinguish those namespaces. Business Settings showed one employee with Test app access. A separate Graph app-role lookup returned exactly one tester. Its ID differed from the canonical ID and the app-scoped lookup resolved to the expected employee. The owner approved pinning that mapping. The earlier token was discarded so its actual user ID cannot be reconstructed. Unclassified error 190 from a different submission remains separate.

| ID | Evidence and expected behavior | Actual result | Status | Resolution and retest |
| --- | --- | --- | --- | --- |
| ID01 | Live portfolio owns app and linked Messaging account | Ownership, employee role, app, two WhatsApp assets and two installed scopes confirmed in Business Settings | PASS | No elevation |
| ID02 | Independent Graph role matches employee | Sole tester matches the pinned employee name. Administrator system-user listing was denied to the app credential | PASS | Canonical ID retained, separately approved scoped ID pinned |
| ID03 | Prior token should pass only for the scoped employee | Legacy guard rejected the input at the user comparison | FAIL | Guard corrected. Fresh live token retest blocked |
| ID04 | Automated pin, scope, expiry, membership, backoff and secret handling | 18 tests passed on Windows and Oracle using synthetic input | PASS | Includes a negative canonical-ID regression |
| ID05 | Host encryption protects pending credentials | Random-data round trip passed and key mode was 0400. Host filesystem reported unencrypted | PASS | No plaintext candidate needed |
| ID06 | Windows SSH transport delivers exact input | Synthetic 64-byte count matched | PASS | Real user drop pending |
| ID07 | Live token and identity validation, direct number and WABA access | No replacement submitted under new guard | BLOCKED | Requires private generation and confirmation |
| ID08 | Outbound messaging, native contact request and confirmation | Running backend reports missing token and both switches off | BLOCKED | Validate before enabling. No invitation changes |
| ID09 | Operator monitoring catches failure | Timer active and flags for missing credential and disabled features present | PASS | Local journal only |
| ID10 | Production dependencies remain available | Private readiness 200, PostgreSQL with PostGIS 3.6.4, healthy backend, Valhalla, Nginx syntax and controller checks passed | PASS | No application service restarted |
| ID11 | HTTPS and monitoring access controls | Public health routes returned the configured 404, monitoring returned 401 and unauthenticated callback verification returned 403 | PASS | Restrictions preserved |
| ID12 | Socket handshake | HTTPS Engine.IO opening packet received | PASS | Authenticated session recovery untested |
| ID13 | Existing user sessions, auth providers, notifications, groups, outings, invitations and places | Firebase and jobs ready, FCM configured. No account-level workflows exercised | BLOCKED | Requires consented device session |
| ID14 | Real visible, username, hidden, contact and Flutter scenarios | No ADB device and no verified hidden test session | BLOCKED | Preserve existing sign-in. Earlier results below remain historical |
| ID15 | Reject other accounts | Three account mismatch events counted in production, without source details | PASS | No evidence linking those events to affected users. No WABA allowlist expansion |

The full prior scenario matrix below records earlier isolated tests and device evidence. It does not establish post-change acceptance. See the [replacement and rollback guide](../development/WHATSAPP.md#oracle-token-checks-and-replacement). Changes were limited to guard, operator transfer tool, host identity settings, host key, local tests and documentation. No app rebuild, database change, invitation, credential revocation or Drive publication occurred in this follow-up.

## Findings and limits of attribution

A WhatsApp username does not establish whether the business can see the phone. The approved username account's earlier recovery reached the reset form. Its retained challenge has a verified message digest, both identifiers and one consumption. A new no-session diagnostic from the A56 to the official chat on the final release incremented `messages_received`, `dual_sender` and `reply_unconfigured` once each. PostgreSQL recorded one recent event, no new challenge and no change to any prior proof. The invalid-signature counter came from the separate negative HTTPS check. No password was submitted.

The production sample contained three retained challenge rows. One was cancelled and two were consumed. Only one recorded sender type, `both`. No BSUID-only failure was retained. Inbound bodies, contact cards, codes, session credentials and phone numbers were excluded from evidence. The service classifies signed events and retains digests, so historical payloads cannot be reconstructed from this sample. It would be incorrect to attribute all user reports to number hiding. For the next affected attempt, record only UTC time, app status, request ID and bounded counter changes. Distinguish an App Check failure, wrong destination, incomplete draft, number mismatch, expiry and sender omission.

Two concrete failure mechanisms were confirmed.

1. The private environment entry for the Meta messaging token is empty, and the native contact request switch is unset. Reverse verification accepts inbound messages without an outbound credential. Replies were skipped on the live diagnostic.
2. The earlier application required a second draft for a native self-share without a reply reference. Meta's own example omits that reference. This could leave the user pending while the number stayed hidden. The correction was verified with isolated payloads and a real PostgreSQL instance.

## Provider and identity

[Meta's BSUID specification](https://developers.facebook.com/documentation/business-messaging/whatsapp/business-scoped-user-ids) describes number visibility exceptions for recent phone-based interaction within 30 days on the relevant business number or inclusion in the contact book. BSUIDs also appear for users without usernames. A username change leaves the BSUID intact. A number change regenerates it. Optional parent identifiers for enrolled portfolios are unnecessary here. The Firebase UID and existing normalized verified phone remain the account record. The system never links accounts by username, display name or BSUID.

| Observation | Result |
| --- | --- |
| Developer dashboard recheck | PASS · Published app, HTTPS Oracle callback ending in `/webhooks/whatsapp`, `messages` subscribed at v27.0. A genuine event reached the correct account and phone ID. |
| WABA, number and template inventory | PASS · [Earlier account audit](WHATSAPP_VERIFICATION_20261227.md) observed a Connected number, High quality and number-level subscription. No new templates, billing changes, parent-ID enrollment or subscription were required for the documented interactive route. |
| Number fields | `messages[].from` and envelope `contacts[].wa_id`. Corroborate and normalize. A confirmed different number is a mismatch. Never invite a known different account to override its identity. |
| Scoped identifiers | `messages[].from_user_id` and envelope `contacts[].user_id`. Use opaque BSUID for routing. Partial number visibility with a consistent ID can initiate the prompt. A conflicting identifier fails closed. |
| Request | Send Graph v27.0 to the phone-number messages endpoint, addressing `recipient` with the BSUID. Use interactive type and action name `request_contact_info` inside the user-initiated window. The native label is controlled by WhatsApp. Use the persisted application language for request and success. |
| Self-share | [Meta contacts webhook](https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/reference/messages/contacts) under `messages`, type `contacts`. Require card `origin=contact_request`, exactly one consistent normalized WhatsApp ID, no vCard or forwarding evidence and no conflicting display number or sender number. Reject `other` and missing origin. |
| Authorization | BLOCKED · The earlier restricted system-user token request selected `whatsapp_business_messaging` and `whatsapp_business_management` for 60 days. Installation, actual scope, expiry, asset access and live BSUID send acceptance remain unverified. The historical December 15 pilot involved different permissions and a resend. |

## Implementation

The [state and sequence diagrams](../development/WHATSAPP.md#bsuid-and-contact-verification) show both branches. The [HTTP contract](../API_CONTRACTS.md#reverse-whatsapp-verification--bsuid-contact-sharing) keeps existing status values. This is reverse verification using a 192-bit draft challenge and a separate 256-bit private credential. There is no separate numeric SMS or WhatsApp OTP.

- Check exact body HMAC, WABA, destination, sender, exact draft and expiry. The normal visible match bypasses the prompt. Reserve one outbound request per eligible challenge and store keyed digests only.
- Require the same BSUID. If supplied, a reply WAMID must reference the exact outbound prompt. Otherwise serialize lookup and reservation per sender with a PostgreSQL transaction lock. Reject overlapping prompts at the signed event second or at delivery. Require an accepted prompt with a stored outbound digest. Never select by recency or by searching for the shared phone.
- Deduplicate the event and conditionally update the challenge in one transaction. A fast response before Graph acknowledgement can receive 503 for retry. Confirm only a new VERIFIED transition. The original account action consumes the private credential once for the same purpose and actor. No account setting changes during contact processing.
- Flutter keeps Provider, secure session restoration, resume checks, bounded polling and owner guards. Accepted prompts offer Open WhatsApp and Check Verification. The screen explains automatic continuation in Arabic and English. Legacy CONTACT_RECEIVED remains compatible. If the button is unavailable, retry with a visible sender or start again. A typed number or ordinary card is insufficient.
- Protected operator diagnostics separate inbound configuration from request and reply configuration. Counters contain bounded event names. Production limits are five attempts, 300 seconds, five starts per phone or installation per hour and 30 per IP. Generic unsolicited replies are limited per sender. An API send acknowledgement is distinct from device delivery. Confirmation is best effort. An interrupted outbound call can require starting a new challenge after timeout.

## Test matrix

PASS in the automated column covers isolated tests only. The Oracle test database used a disposable PostGIS container with no external network. Graph calls were replaced by test responses. The first rehearsal hit HTTP 500 because the fixture lacked the loopback TLS setting. Correcting the fixture and repeating the full run yielded **40 passed, 0 failed, 0 skipped**. All 31 migrations applied from scratch. The Flutter run yielded **64 passed** after changing the old resend expectations and reviewing the updated reference screens.

| Scenario | Automated | Live evidence |
| --- | --- | --- |
| Visible phone without BSUID | PASS | NOT TESTED · no separate account |
| Username account with visible number and BSUID | PASS | PASS · previous recovery and new dual-sender diagnostic |
| Existing verified account | PASS | PASS · Verified badge on the upgraded A56 and intact earlier consumed proof |
| First-time signup and purpose-bound consumption | PASS | NOT TESTED · no disposable new user |
| Valid hidden draft, automatic prompt, Arabic and English copy | PASS | BLOCKED · messaging credential and eligible session |
| Official self-share with and without reply ID, no resend | PASS | BLOCKED · no real share on this release |
| Visible and shared number mismatch, limit exceeded | PASS | NOT TESTED |
| Third-party, forwarded, vCard, multiple or contradictory numbers | PASS | NOT TESTED |
| Typed number, unsolicited or pre-draft share | PASS | NOT TESTED · diagnostic used ordinary text |
| No active session, no state transition | PASS | PASS · one real event and unchanged challenges |
| Invalid or edited code, expiry, cancellation, reuse | PASS | NOT TESTED |
| Missing sender, malformed body, wrong WABA or phone ID | PASS | NOT TESTED |
| Bad HMAC and missing App Check | PASS | PASS · 403 webhook, 401 create, status and cancel |
| Duplicate events and cards, early or delayed responses | PASS | NOT TESTED |
| Two users, parallel same-phone sessions, wrong request | PASS | NOT TESTED |
| Username change, changed BSUID and sender conflict | PASS | NOT TESTED |
| Ignored prompt timeout | PASS | NOT TESTED |
| Explicit client decline | NOT TESTED | BLOCKED · no documented decline signal assumed, pending until cancel or expiry |
| Disabled or rejected request and provider outage | PASS | FAIL · token absent and request disabled |
| Separate backend processes and single consumption | PASS | NOT TESTED · no live in-progress session during cutover |
| App restoration, offline retry and resume after share | PASS | BLOCKED · new native share unavailable |
| Egyptian, Arabic-Indic and international numbers | PASS | NOT TESTED · no international test account |
| Arabic RTL, English LTR, light and dark, larger text | PASS | NOT TESTED · full physical matrix |
| New successful WhatsApp confirmation | PASS | BLOCKED · no outbound token |
| Separate numeric OTP delivery | NOT TESTED | NOT TESTED · no such provider in this flow |

## Production promotion and recovery

A backend-only blue-green release was followed by a second promotion covering delayed events. Final release `e3a8b45c-wa-auto-b90053a7b147` uses the previously deployed image plus six compiled files. All six SHA-256 hashes matched local output. The active green image is `sha256:e7725a0048e53d8698db8c28f6d8825226463e9d38b220eb457390e8d8903afb`. Nginx validation, controller smoke checks, private readiness, PostgreSQL, Valhalla and operator status passed. Public health routes returned the intended 404. The private subscription challenge returned 200 for the configured token and 403 for the negative control. The sampled backend log reported zero error-level lines.

Production is the self-hosted `yalla5roga_database_v2` with 31 migrations. The additive WhatsApp migration was already applied before this patch. No production DDL, database restore or account rewrite was needed. Prisma validation, strict type checking, compilation and redacted source scans passed. This backend has no separate lint command. The repository excludes automated tests and golden files from Git per its [testing guide](../development/TESTING.md). They remain in the local workspace.

For immediate rollback confirm both recover tags still reference `sha256:df7edd64295a38131892acb0bd45897eba8dce005d921e7675709f6080a8f88e` and use `sudo yalla5roga-rollback backend recover`. This reverts the delayed-event refinement. For the baseline before automatic sharing, the retained `yalla5roga-backend:pre-wa-auto` must match `sha256:b631bb30dff2f09fddac96089c7e2effbb898c6d0bd061ea2d8622fd1c6fd792`. Use the [approved local backend promotion](../../VPS_DEPLOYMENT.md) with that image. Recheck readiness, upstream, callback, private diagnostics and challenge consumption. Preserve the additive schema.

## Required live acceptance

1. Provision the approved messaging credential through the secured server environment channel. Automatic approval review blocked clipboard transfer because other applications could read the secret. No token was extracted or copied. The final private check still showed an empty WHATSAPP_ACCESS_TOKEN and no WHATSAPP_CONTACT_REQUESTS_ENABLED setting. Validate actual permissions, expiry, number ownership and asset access before enabling the request flag and reloading via the controller.
2. Use an independent test session and a WhatsApp account whose signed message actually omits the number. Preserve the owner's current signed-in A56 session. Send the original draft once, observe the native prompt, tap it, and correlate the sole request, self-share, verification, confirmation and single consumption. Repeat with a wrong number and ordinary contact to confirm rejection.
3. Record only aggregate outcomes, time and redacted screens. Local evidence is in the workspace under `.release-evidence/whatsapp-fallback`. The signed message test is recorded in `live-inbound.log`, deployment in `deploy2.log`, post-deployment checks in `live-final.log`, and focused suites in `oracle-final.log` and `widgets-final.log`.

## Signed Android release and device evidence

The build command was `pnpm build:apk:production`. All three APKs contain the Oracle production host and new sharing copy. Each passed Android v2 verification against the prior signer. The build warned about intermediate DWARF data. Inspection with the NDK's `llvm-readelf` found none of the checked debug information, line, string or abbreviation sections in any packaged Flutter `libapp.so`. The production release exposes no Dart debug service, so the application was reopened after installation. Focused analysis was clean. Full Flutter analysis reported 55 informational findings, zero warnings and zero errors. None related to the changed verification files.

| Signed APK | Version code | SHA-256 |
| --- | --- | --- |
| Yalla5roga-v1.0.2-arm64-v8a.apk | 2004 | `c110b3fc112727f7d4959d4798751e5da4b0ad3a9753c98eb3e591b4155769eb` |
| Yalla5roga-v1.0.2-armeabi-v7a.apk | 1004 | `cb795aae406db56542899f2ed902a18eb783ce83f977b47e41ffc1bea80266e1` |
| Yalla5roga-v1.0.2-x86_64.apk | 4004 | `2f0b2d2939497119626dc301e8108d73cb390c6d6fdfebf1b03b3028240ef50b` |

PASS · Galaxy A56 SM-A566B. Installed ARM64 with `adb install -r`, verified the hash of the installed base APK, and reopened the app. Signed-in navigation returned. Settings showed the phone and Verified badge. The authenticated account was preserved. The live WhatsApp diagnostic used the same physical device with the final backend. No new recovery or hidden-number proof was attempted on the replacement APK because the only Android profile was already signed in and outbound messaging was unavailable.

The source and first report are in commit `1d05025e`. The release folder also contains an older app bundle. This task updates APKs only. Version name 1.0.2 and existing split version codes were retained per the build conventions.

PASS · All three existing Google Drive APK files were updated in place. Fresh Drive metadata matched each local SHA-256 digest, byte count, name and original file ID. The AAB and sharing permissions were left unchanged. The local evidence folder includes `galaxy-verified-badge.png` (only the green badge from the installed app), `apk-verification.json` and `compiled-hashes.log`. The badge confirms the existing account’s verified status only.

The local Graphify incremental refresh updated graph.json, graph.html and GRAPH_REPORT.md. The refreshed graph located the new outbound configuration helper. The test and UI reference paths remain outside the tracked source tree.
