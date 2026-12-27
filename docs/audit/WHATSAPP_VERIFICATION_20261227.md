# WhatsApp verification engineering and QA report

This records the first deployment. The [automatic fallback follow-up](WHATSAPP_FALLBACK_20261227.md) supersedes its context-free resend behavior, active release and recovery tags.

## Release assessment

The WhatsApp verification hardening is live on Oracle Frankfurt. The release controller promoted `e3a8b45c-wa-audit-1f625df51596` to the healthy green slot. The existing production PostgreSQL and Valhalla services continued serving during the switch. Wider distribution and the complete hidden-number flow are on hold until production outbound messaging and an eligible account are verified.

The Galaxy A56 ran a real, visible-number recovery test against the pre-cutover production build. The app opened the Yalla 5roga Business chat, sent the original draft and returned to Reset password. A read-only Oracle query observed exactly one corresponding recent recovery row with `sender_identity_type=both`, a verification timestamp, a consumption timestamp and state `CONSUMED`. No password was submitted. The updated signed production APK was installed in place after promotion. It opened the signed-in app and displayed the existing Verified badge in Settings. The user asked to preserve the current signed-in session, so the recovery flow was not repeated on the new APK.

## Existing architecture and findings

Flutter creates a reverse verification challenge using an attested API request. The backend stores the expected normalized phone, purpose, actor where applicable, language, lifetime, challenge digest and private capability digest. The Flutter app opens the official WhatsApp chat with the challenge draft. Meta posts the inbound message to Nginx and the Oracle Express backend. The backend correlates a signed message with the challenge in PostgreSQL. Flutter polls with the private capability and submits it once to the original signup, recovery, phone change or deletion use case. Existing verified accounts use the established authentication and authorization path.

The pre-existing work accepted official-looking contact events without an exact request reference, selected a recent BSUID challenge by recency and could clear previous bindings when another draft arrived. The handler also consumed the deduplication key separately from the contact or text proof transition. Flutter showed an indefinite processing state without a resend action and preferred a raw pending contact flag over the server's computed timeout status.

## Meta and Oracle audit

| Check | Status | Observed result |
| --- | --- | --- |
| Provider and API version | PASS | Direct Meta Cloud API. The published Meta app and active Oracle runtime use the v27.0 messaging webhook configuration. |
| Account and phone registration | PASS | WhatsApp Manager displayed the Yalla 5roga number as Connected with High quality. The developer panel displayed the Messaging Account ID and Phone Number ID. Identifiers are omitted here. |
| Callback configuration and event subscription | PASS | The app callback targets the Oracle HTTPS endpoint. The `messages` field is subscribed at v27.0 and number-level Subscribe webhooks is on. |
| Callback verification secret | PASS | The active runtime accepted the real Meta delivery. After promotion, the private live callback returned the expected challenge with the configured token (HTTP 200) and rejected a fixture token (HTTP 403). Public HTTPS also rejected an unsigned POST. |
| Live Meta permissions and access token | BLOCKED | The existing Employee system user has partial Phone numbers and Messages access. Meta generated a 60-day token with `whatsapp_business_management` and `whatsapp_business_messaging`. Automatic approval review blocked copying it to the system clipboard because other local applications could read it. The running container reported no token. A follow-up read-only check found the private environment entry empty. Token installation, scope validation against Graph, and outbound delivery remain pending. |
| Username and BSUID support | PASS | Meta documents additive sender identity fields and a phased username rollout. The live visible recovery recorded both identifiers. An actual hidden-number webhook is still pending. |
| Native Share Contact Info compatibility | PASS | Meta documents in-chat `request_contact_info` and the native locale-dependent button. This flow needs an authorized runtime token. The native button was not exercised live. |
| Template inventory | PASS | WhatsApp Manager displayed six active templates among seven rows. The inventory included invitation and utility templates. No authentication or contact-request template appeared. The in-window interactive flow needs neither. |
| Oracle services and TLS | PASS | Blue-green promotion completed. Private backend, infrastructure and routing health passed, PostgreSQL remained available, Nginx configuration passed, and public TLS validation returned no error. The webhook returned 403 for an unsigned request and the verification API returned 401 without App Check. |
| Runtime version and database | PASS | Live PostgreSQL `yalla5roga_database_v2` had 31 applied migrations. The WhatsApp migration checksum matched the workspace. The existing migration was used as applied. The recent backup archive was readable via `pg_restore --list`. |
| Messaging restrictions and delivery | BLOCKED | No business-initiated message, template, billing or account permission changes were made. Account-level outbound capability requires a Graph check and a customer-initiated test using the staged credential. |

The Meta documentation describes `contacts[].origin=contact_request` for native self-share and `origin=other` for direct contact sharing. Its contact example omits `context.id`. Placeholders and exact provider fields were checked before implementation. [Meta BSUID and contact request specification](https://developers.facebook.com/documentation/business-messaging/whatsapp/business-scoped-user-ids)

## Implementation and security

- The webhook accepts legacy phone-only, BSUID-only, and combined sender identities using Meta's envelope and message fields. Names and usernames are display data. BSUIDs stay opaque. Group messages, missing sender fields and contradictory identity pairs cannot advance an individual proof.
- A BSUID-only draft reserves one native contact request on its own challenge. The binding and replay claim are persisted atomically. Meta's returned outbound message ID is stored as a keyed digest. Concurrent challenges do not transfer or remove another binding.
- An inbound contact needs the native origin, a fresh timestamp and unambiguous Meta WhatsApp ID. Cards received by manual sharing, forwarding and mismatched recipients are rejected. Exact request WAMID and the same opaque sender are required for direct proof completion. The replay claim and proof update commit in the same Postgres transaction.
- A context-free contact can show a resend instruction after a matching authoritative number. It cannot verify the challenge itself. The user resends the original message so the matching visible number and unique draft provide the proof. If Meta leaves the number hidden and omits request context, the fallback cannot finish. No SMS provider is configured.
- The status contract remains additive, with server-owned expiry, a private capability, App Check, polling on foreground resume and secure storage for restoring the original challenge. Challenges have a creation quota, attempt cap, expiry and single-use consumption. Status and creation are served with `Cache-Control: no-store`.
- Localized Arabic and English messages cover verification-specific states while throttling generic replies. Flutter presents the contact resend or unavailable state, mismatch actions, reconnect and retry without adding a screen. A numeric OTP is outside this reverse verification flow.

See the [state and sequence diagrams](../development/WHATSAPP.md#bsuid-and-contact-verification) and [API contract](../API_CONTRACTS.md#reverse-whatsapp-verification--bsuid-contact-sharing).

## Scenario matrix

PASS means the named column has direct evidence. BLOCKED means a specific prerequisite is missing. NOT TESTED means the scenario was not exercised in that column. Synthetic Meta payloads and outbound HTTP doubles are confined to the automated column.

| Scenario | Automated | Production / physical |
| --- | --- | --- |
| Matching visible sender | PASS | PASS on the pre-cutover production app |
| Visible phone mismatch and retry cap | PASS | NOT TESTED |
| Legacy phone-only and phone plus BSUID | PASS | PASS for combined identity only |
| Hidden sender with valid BSUID | PASS | BLOCKED pending eligible account run |
| Automatic native contact request | PASS with provider double | BLOCKED pending outbound credential |
| Official self-share with exact request reference | PASS with signed fixture | BLOCKED pending interactive delivery |
| Official self-share without request reference and signed resend | PASS with fixture | BLOCKED pending interactive delivery |
| Mismatched shared phone | PASS | BLOCKED pending interactive delivery |
| Manually shared third-party contact | PASS | NOT TESTED |
| Forwarded card and ambiguous multiple numbers | PASS | NOT TESTED |
| Missing identity, invalid schema and wrong business/destination | PASS | NOT TESTED |
| Invalid or missing webhook signature | PASS | PASS for unsigned HTTPS request |
| Duplicate webhook and single-use completion | PASS | PASS for successful single consumption. Live replay was not injected. |
| Stale and out-of-order delivery | PASS for stale, unsolicited and early-ACK retry | NOT TESTED |
| Expired verification draft and session | PASS | NOT TESTED |
| Reused verification proof | PASS | NOT TESTED |
| Contact before challenge or after expiry | PASS | NOT TESTED |
| Concurrent sessions and wrong-request contact | PASS | NOT TESTED |
| Two different users and same-BSUID parallel challenges | PASS | NOT TESTED |
| Username changes with stable BSUID | PASS with fixture | NOT TESTED |
| Changed BSUID cannot complete the bound proof | PASS with fixture | NOT TESTED |
| User refuses or ignores the native question | NOT TESTED with WhatsApp client | BLOCKED pending interactive delivery |
| Contact-request provider rejects the operation | PASS with provider double | BLOCKED pending outbound credential |
| WhatsApp provider outage and fallback | PASS with provider double | NOT TESTED |
| Backend restart during active verification | NOT TESTED | NOT TESTED |
| App restart and restored verification | PASS with secure-store fixture | NOT TESTED |
| Offline and reconnect | PASS with Flutter fixtures | NOT TESTED |
| Return from WhatsApp and consume recovery | PASS | PASS against pre-cutover production |
| Egyptian and international E.164 normalization | PASS | PASS for the tested Egyptian number only |
| Rate limits and brute-force defenses | PASS | NOT TESTED |
| Arabic and English Flutter layouts, light and dark | PASS | NOT TESTED for live WhatsApp reply delivery |
| Existing verified account and purpose/actor checks | PASS | PASS for pre-cutover account recovery and for preserving the signed-in account and Verified badge after upgrading the APK |
| Signed production APK, Oracle target and installation | PASS | PASS. ARM64 release installed in place on the Galaxy A56 as version 1.0.2, code 2004. |
| Fresh recovery on the upgraded APK | PASS with fixtures | BLOCKED by the request to retain the current signed-in session. |
| Numeric OTP delivery, retry, expiry and completion | NOT TESTED. The product uses a reverse challenge. | NOT TESTED |
| Outbound WhatsApp confirmation after durable proof | PASS with provider double | BLOCKED pending outbound credential |

## Build, deployment and rollback

The backend checks passed 36 of 36 on a temporary native Oracle PostGIS database isolated from production and external networking. The full 31-migration chain applied from an empty database. Prisma validation, strict TypeScript compilation and the secret scan of the five promoted modules succeeded. The native patch image layered those modules over the previously running image, preserving the deployed runtime dependencies, schema and unrelated backend code.

Production promotion used the current blue-green controller. The previous image is preserved as `yalla5roga-backend:pre-wa-audit` and in both controller recovery tags. If a live regression requires rollback and the tags still point to that image, use the existing operator runbook and run `sudo yalla5roga-rollback backend recover`. Check the active slot and dependencies afterward. This patch uses the already-applied additive migration. Leave it in place when rolling back the image. See the [Oracle deployment runbook](../../VPS_DEPLOYMENT.md).

The full Flutter analyzer reported 55 info-level findings outside the affected verification code. Focused analysis found no issues in the five changed verification files. All 63 Flutter tests passed, including English and Arabic, light and dark themes, text scaling, session restoration and reconnect behavior. The device is running the signed release flavor, which has no Dart debug service.

The signed build followed `pnpm build:apk:production` and produced three architecture splits. The ARM64 APK passed Android APK Signature Scheme v2 verification. Its packaged code contains the revised contact-sharing UI and the configured production Oracle HTTPS origin. The installed APK evidence is under `.release-evidence/whatsapp-20261227/Yalla5roga-v1.0.2-whatsapp-arm64-v8a.apk` in the workspace. Its SHA-256 is `9264a7609a4b459ebf9fc305a3c6372ce2d64e284cc79a824ac54c2528214211`.

Graphify was queried before source inspection and refreshed with `graphify update .`. The refresh updated graph.json, the aggregated graph.html, and GRAPH_REPORT.md. The automated test suites are in the workspace's existing ignored test paths.

## Evidence and remaining work

- Upgraded device evidence. The signed-in session remained available and Settings showed Verified. `galaxy-a56-existing-verification-redacted.png` contains the cropped badge only. It does not depict a new contact share or a verification completed after installation.
- Baseline physical test. One real WhatsApp draft, one verified and consumed Oracle recovery challenge, Reset password reached. Credential values, phone numbers, message IDs and application secrets are excluded.
- Post-cutover public checks. Unsigned webhook HTTP 403, unattested challenge HTTP 401, valid HTTPS, green slot healthy. A private database check found the recovery proof linked to an inbound message digest, confirmed PostGIS 3.6.4 and the runtime grants on the four WhatsApp tables, and found zero error-level backend lines in the sampled window.
- Release prerequisites. Securely provision the authorized Meta token, enable `WHATSAPP_CONTACT_REQUESTS_ENABLED` after validating the credential, and test the official button with an eligible account whose number is absent from the signed inbound webhook. Do not enter a real account's new password during QA.
