# Reverse WhatsApp phone verification

The local QA checkout keeps Flutter comparison boards and host test instructions in `docs/development/whatsapp-verification/`.

## Release state

The production number is +201094096834. Its WhatsApp Manager profile shows Yalla 5roga and the app logo. The public business page is [Yalla 5roga](https://yalla-5roga.web.app/). The number is connected. The Meta app is published with the [privacy policy](https://yalla-5roga.web.app/privacy.html). Oracle reverse verification is enabled. The signed Galaxy A56 APK passed live recovery through proof consumption. The visible recovery baseline predates the automatic self-share patch. Its live acceptance status is in the [fallback report](../audit/WHATSAPP_FALLBACK_20261227.md).

## Oracle token checks and replacement

The employee system user offered **Never** on 27 December 2026. It has two WhatsApp scopes, `whatsapp_business_messaging` for delivery and `whatsapp_business_management` for account and number checks. A permanent token is still revocable. Asset removal, a role change or a business restriction can interrupt sending. The linked Messaging asset offers template access or full access. Full access includes assigning users and viewing payment information. Do not grant that role just to diagnose a token.

On 27 December the validated user could read the phone but Meta refused the first production native request. After explicit owner approval, the employee received **Everything** on the linked Messaging asset only. The next real request was accepted and the Arabic button arrived. The token scopes stayed unchanged. Reassess the broader asset role if Meta offers a narrower sending role. A passing token check alone cannot prove delivery. Check the permission-denied and failed-send counters, then verify a consented real response.

### Identity and approval

Meta [distinguishes canonical and app-scoped IDs](https://developers.facebook.com/docs/business-management-apis/system-users/create-retrieve-update/). In the root-only `whatsapp-identity.json` beside `backend.env`, preserve the canonical employee ID as `user`. Pin the independently verified `app_scoped_user` for Graph comparisons. The other string fields are `app`, `portfolio`, `waba` and `phone`. Verify ownership and the canonical assignment in Business Settings and correlate the app's tester role and identity using the app credential. If ambiguous, require an authorized business administrator to verify the app-scoped listing. Get explicit approval before changing pins. Never learn an expected identity from the token under test. The portfolio relationship is checked administratively. The guard rechecks the application's assigned tester, both configured assets, [token metadata](https://developers.facebook.com/docs/graph-api/reference/debug_token/), exact WhatsApp scopes, Never expiration, phone membership and direct phone access. Live messaging still requires separate evidence.

### Private transfer

1. On the Oracle host, initialize the approved local key once with `sudo systemd-creds setup`. Keep its permissions root-only. Host encryption protects ciphertext separately from the host key. It cannot protect against a compromised root account. The guard seals the candidate under `/run` for at most two hours. A reboot removes it.
2. Build [WhatsAppTransfer.cs](../../backend/monitoring/WhatsAppTransfer.cs) with the trusted Windows .NET Framework compiler using `/target:winexe /reference:System.Windows.Forms.dll /reference:System.Drawing.dll`. Launch it with the approved Oracle IP and private key file path as its only arguments. Verify the host key independently first. Adding `--probe` sends 64 synthetic bytes to a remote counter. The tool uses Windows OpenSSH with host verification, no shell on Windows and no agent forwarding.
3. In [Business Settings](https://business.facebook.com/latest/settings/system_users/), select Yalla 5roga, the Yalla 5roga WhatsApp API employee, the Yalla 5roga app, Never and the two scopes above. Stop automation, recording and sharing before generating. Only the operator generates the token. Select its text and drag it straight to the private window. Do not use Copy or a clipboard. Only the receiving window requests screen exclusion. Meta may show the value or a drag preview. Use a private desktop. Never drag across unrelated windows. If selection or drag is unavailable, stop. The separate interactive SSH command `sudo /usr/local/sbin/yalla-whatsapp-guard stage` accepts manual hidden input only.
4. The window sends the selected text via the SSH input pipe to the fixed `receive` command. It never displays it. Close the Meta dialog and confirm private submission before running `sudo /usr/local/sbin/yalla-whatsapp-guard validate-pending`. A receipt is not validation. A rejection blocks installation. The encrypted upload remains unusable after expiry. Clear an abandoned candidate by its exact root-owned path after confirming the operator no longer needs it. Never print the file or use a decrypted file as an intermediate.

Before activation, revalidate the candidate and preserve a private backup of the current environment. Atomically replace only the token and the two verification switches in the environment file, preserving owner 0, group 1000 and mode 0440. Leave invitation delivery unchanged. Use the [blue-green controller](../../VPS_DEPLOYMENT.md) with the existing production image. Verify readiness, the private monitor, a real approved outbound reply and a signed self-share before retiring an old credential. On failure restore the protected environment with the original permissions, repeat the controller update and check readiness. Remove the temporary candidate after successful deployment or abandonment. Never revoke all tokens as part of a single-credential change.

The timer checks the active slot and Meta every five minutes. Inspect `sudo systemctl list-timers yalla-whatsapp.timer`, `sudo journalctl -u yalla-whatsapp.service -p err` and `sudo cat /var/lib/yalla-whatsapp/status.json`. The local journal records failures. Transient Graph failures back off for 10, 20, 40 and then 80 minutes while backend checks continue. An expiring credential is rejected, with a separate alert inside 15 days. New submission failures are counted once per observed change. These counters cover reply failures, unconfigured replies, denied or failed contact prompts and invitation failures. A send accepted by Meta can still fail later. Check signed delivery events and the challenge's contact request status separately. No external paging destination is configured by this timer.

For a closed or interrupted SSH window, inspect only `sudo cat /run/yalla-whatsapp-candidate.status`. This root-only file contains the timestamp, validation step and a fixed result code. A pending step can indicate a disconnected prompt. Rejected interactive input is discarded. An encrypted upload stays isolated from the live environment. An existing candidate cannot be overwritten by another prompt. Never print the candidate itself.

For an unclassified Meta error 190 in token metadata, staging also checks the same credential against the read-only Graph `me` endpoint. An identity match helps diagnose configuration problems. It cannot override a failed token inspection or authorize a deployment.

## Oracle investigation on 26 December 2026

The active configuration is the self-hosted stack's private backend.env mount. Check the running process through the container environment loader. A new docker exec process without that loader does not see the mounted settings. The retired production.env and local build definitions are not authoritative.

The original API returned 503 before challenge creation. Both WhatsApp flags were false and App Check defaulted to monitor mode. Meta lacked an application callback and the account subscription was off. The Meta health check later reported app error 141011. Granting management and messaging permissions for the registered account cleared the app error. The refreshed messages subscription and the phone-level callback matched Oracle. A signed dashboard fixture with a different account ID was rejected as intended.

The installed signed APK came from outside Play. The [Firebase off-Play configuration](https://firebase.google.com/docs/app-check/android/play-integrity-provider) accepts unrecognized versions and explicitly requires MEETS_DEVICE_INTEGRITY. Android app recognition is consequently weaker than Play-only distribution. Review it before Play release. Real HTTP and Socket.IO tokens passed on the Galaxy. No debug provider was enabled.

Oracle runs APP_CHECK_MODE=enforce with the app allowlist and both WHATSAPP_ENABLED and WHATSAPP_REVERSE_VERIFICATION_ENABLED true. PHONE_VERIFICATION_PROVIDER is whatsapp_reverse. The host controller expects HTTP 401 with APP_CHECK_REQUIRED on an unattested places/version probe in enforce mode. Keep checking deep readiness, the worker lock and an actual attested mobile request after each release. The controller is in the ignored deploy tree and must be preserved when provisioning a new host.

At 21:03 UTC the test phone reached the new-password form after a real incoming message, valid sender, challenge verification and single consumption. No password was changed. Negative requests without App Check returned 401 on creation, status and cancellation. The test covered a sender with a visible number. Automated contact prompts and invitations remain off. Monitor app_check_total for rejected clients and whatsapp_events_total for account_mismatch, destination_mismatch, messages_received, scoped_sender and phone_sender. Recheck delivery after the temporary authorization expires. Never place an Explorer token in production.

### Client and API failure behavior

Creation returns 201. Status and cancellation accept only the UUID and private credential and return 200 with state. Repeated cancellation returns the stored terminal state. The client never treats a cancellation response as verification. The installation, IP and phone quotas still apply to new requests. The client preserves the live challenge during transient polling errors and respects terminal states. Changing an editable phone clears the form number after cancellation. Ordinary cancellation leaves the number intact. The action is absent for fixed numbers and deletion. Recovery restores the matching request token with the challenge. Re-enter the same flow after restart.

Correlate the response X-Request-ID with the sanitized request record. WHATSAPP_UNAVAILABLE (503) indicates a provider configuration gate. VERIFICATION_INVALID (401) indicates an invalid proof and APP_CHECK_REQUIRED (401) is separate from session authorization. INVALID_PHONE (400) and VERIFICATION_RATE_LIMITED (429) are independent of account existence. Never log messages, credentials, links, query strings, phone numbers or authentication headers.

## Galaxy A56 live result on 15 December 2026

The isolated Android pilot completed real sender verification. Meta delivered a signed message containing only a business-scoped user ID (BSUID). The previous handler skipped it because it lacked both messages[].from and contacts[].wa_id. The updated status returned phoneRequired and the phone showed sharing guidance. The BSUID alone never authorized the challenge.

The phone asset had Messages permission, and the linked Messaging account had only template access. A direct interactive contact request returned Meta error 10 with that combination. After a temporary, explicitly approved full grant on the Messaging account, a separately issued request to the authorized test phone succeeded. WhatsApp displayed Share Contact Info. The signed contact response included the sender phone, but the contact card itself did not complete verification. Resending the original challenge produced a matching sender, contact, destination, full message and valid signature. The database recorded one attempt and transitioned from VERIFIED to CONSUMED. The app displayed Verified once · Replay blocked. No production user or Firebase session was created.

The temporary grant was restored to partial template access, all temporary subscriptions and tunnels were removed, and the pilot APK and USB mapping were removed. The app remains published. The correct production account for subscription and webhook matching is the linked Messaging account. Verify its phone_numbers and subscribed_apps edges, the app messages field and the phone webhook_configuration independently. A successful callback handshake alone does not establish live delivery.

### Hidden sender numbers

The current contact-sharing flow is described in [BSUID and contact verification](#bsuid-and-contact-verification). The December 15 pilot only verified the signed resend after the sender number became visible.

## Galaxy A56 pilot on 14 December 2026

The separate Android build used the Flutter verification widget with a USB connection to an isolated database. WhatsApp displayed the business phone number and Business Account label. The chat photo was not visually verified. Three messages showed Delivered, including a retry and a fresh challenge. The first request was cancelled. The fresh request remained pending at the database check with zero accepted inbound events. No Firebase user was created. Live consumption and replay rejection still need confirmation.

In Meta production setup, check both Configure Webhooks → messages and Register your WhatsApp phone number → Subscribe webhooks for the correct messaging account. The latter was initially off. After enabling it, the switch persisted across reload. Meta verified the callback by GET. POST requests returned 403 during the dashboard sample test. Status alone cannot identify which events Meta attempted to deliver.

On the next pilot use a stable HTTPS callback. Record only timing, response status and aggregate rejection reasons for signature, account, destination, sender and message checks. Compare with Meta delivery diagnostics. Never log callback bodies, query strings, headers, phone numbers or challenge values. Restore the previous subscription state before retiring any temporary endpoint.

## Data flow

1. Flutter posts the normalized phone, purpose, locale and random installation identifier to `/api/auth/whatsapp`. The server limits IP, phone and installation requests. Change and deletion require an active, revocation-checked Firebase custom session. Change also requires the current password on password accounts. Deletion requires the account phone.
2. A new session returns a UUID, a private 256-bit completion credential, expiration and an encoded wa.me link with a separate 192-bit challenge. Only the message goes to WhatsApp. The user must press Send. There is no outbound authentication template, SMS or manual code field.
3. Meta posts the exact body to `/webhooks/whatsapp`. The server checks HMAC-SHA256, object, account, destination, contact and normalized sender before matching the full message. A user ID without a reliable phone cannot authorize anything. Message IDs and proof values are stored as domain-separated HMACs. The account phone is personal data and must remain access-controlled.
4. Flutter stores pending state in secure storage, pauses polling in the background, checks on resume and backs off to eight seconds. Status and cancel use POST with id and credential. Reopening WhatsApp reuses the link. A recovery request and its challenge must be restored together.
5. The caller submits `id.credential` as `phoneVerificationToken` to the relevant existing endpoint. An atomic conditional update consumes one verified, unexpired proof for the matching purpose and account. Signup provisions Firebase identity and requests a custom session. Normal password login is unchanged. Recovery grants only a short-lived reset capability. Phone change preserves the UID. Deletion retains password reauthentication as an alternative.
6. Firebase and PostgreSQL do not share a transaction. If provisioning fails after the Firebase write, reconcile that UID and its verified phone against the active PostgreSQL database and deletion records before retrying. Never merge or delete an identity based solely on a phone match. A consumed challenge stays consumed on downstream failure.

## Pilot checklist

- Keep the existing stable deployment serving older clients. This backend rejects Firebase Phone sessions on REST and Socket.IO even with reverse verification disabled. Deploy separately to a restricted pilot, with a test Firebase project and isolated database. Require a compatible client before moving public traffic. Inventory passwordless legacy users and resolve access before enforcing the cutoff. Never allow a legacy phone token as a substitute proof.
- Use the normal project environment loader for PNPM and Docker. Mount server secrets privately on the Oracle host. Keep credentials out of Flutter, images, Git, Swagger examples, tracing, URLs in access logs and support tickets. Set the production WABA and number IDs, business number, Meta app secret, separate random webhook verify token and independent verification HMAC key. Use at least 32 random bytes for each generated secret. Do not reuse keys across environments.
- Set WHATSAPP_ENABLED=true on the pilot only. Keep WHATSAPP_INVITATIONS_ENABLED=false. The inbound signature path needs the Meta app secret. A messaging token cannot verify signatures. Set PHONE_VERIFICATION_PROVIDER=whatsapp_reverse. The default challenge lasts 300 seconds, with five mismatches and five creations per phone or installation per hour. The IP allowance is six times the creation cap. Enforce Firebase App Check and specify allowed app IDs in production.
- Use [the callback host example](../../deploy/whatsapp.Caddyfile.example) with Caddy and a private backend. For Cloudflare, route only the callback hostname to this listener, use authenticated origin transport, disable caching, redact the verification query and disable body logging. Do not expose local Swagger, metrics, database or app routes. Configure trusted proxy addresses explicitly.
- In the Meta app configure WhatsApp callbacks and subscribe the WABA to messages. GET must echo the exact challenge for the correct verify token. Confirm that altered, unsigned and wrong-destination POSTs fail. A sample callback does not demonstrate delivery from a customer. Complete the Meta app access and publication requirements before relying on live events.
- Verify private GET /monitoring/whatsapp with the monitoring bearer credential. Its booleans indicate local configuration only. Check /health/live and /health/ready separately. Enable WHATSAPP_REVERSE_VERIFICATION_ENABLED only on the restricted pilot. Use served OpenAPI to create a real challenge for an authorized test sender. Have the owner send the prefilled message, confirm sender, name and logo, verified status and a single successful completion. Check UID continuity, custom token sign-in, fresh API and socket authorization, replay failure and each limited-purpose flow.
- Watch yalla_whatsapp_events_total by event, yalla_whatsapp_completion_seconds and yalla_whatsapp_expired_total. Investigate spikes in invalid_signature, rejected and limited or a gap between created, verified and consumed. Hourly cleanup removes expired pending and verified rows, other challenge rows after a day past expiry, and event hashes after eight days.
- Roll back by disabling reverse verification, withdrawing pilot traffic and retaining password login with custom-session checks. Keep the additive migrations and existing UIDs. Revoke exposed credentials if necessary. Never roll back to accepting SMS proof, unsigned messages or a client assertion. Disable Firebase Phone in production only after the compatibility review and explicit cutover approval.

## Security and support

Possession of a WhatsApp account can be compromised by forwarding a challenge, phishing, device compromise or a recycled number. Remind customers to send only challenges they started. Escalate suspected takeover and number reassignment for independent account review. A valid webhook proves Meta sent the event. The sender and private completion credential must also match. Neither the display name nor an incoming code alone is proof of application identity.

## WhatsApp display name and username

Meta returned AVAILABLE_WITHOUT_REVIEW for Yalla 5roga at the TIER_250 messaging limit on 15 December 2026. WhatsApp Manager rejected the request for @yalla5roga because the account was ineligible. Meta's [display name documentation](https://developers.facebook.com/documentation/business-messaging/whatsapp/display-names#display-name-verification) says review starts automatically after the messaging limit increases. Meta's [chat display rules](https://developers.facebook.com/documentation/business-messaging/whatsapp/business-scoped-user-ids#chat-window-display-priority) keep the registered number visible in the business profile.

## Business verification worksheet

The public name is Yalla 5roga (يلا خروجة). The service helps people plan outings and group activities in Egypt. The current category is Event Planning and Service. The public contact is +201094096834 and the logo source is `flutter/assets/branding/yalla_5roga_logo.png`.

Meta declined the shared hosting domain at business verification. Supply a controlled business domain when available and the exact registered name, address and contact information from existing official records. If Meta requests ownership, address or legal evidence, provide genuine issuer documents directly through Meta. This worksheet is an implementation record and cannot serve as an official registration certificate. Complete any personal policy certification and two-step PIN setup privately. No paid verification subscription is needed for this work.

## BSUID and contact verification

Yalla 5roga integrates directly with Meta Cloud API. The production inbound subscription and configured outbound Graph version are v27.0. Meta uses `messages[].from` and `contacts[].wa_id` for visible numbers, and `messages[].from_user_id` and `contacts[].user_id` for the business-scoped identifier. When Meta omits the number, address the interactive message with `recipient` and the opaque BSUID. The native `request_contact_info` interactive message uses the user-initiated chat window. It needs a valid messaging credential and runtime account support. This flow does not send a template or a numeric OTP. [Meta BSUID and contact request specification](https://developers.facebook.com/documentation/business-messaging/whatsapp/business-scoped-user-ids)

- The webhook checks raw-body HMAC, business account, destination phone number ID and consistent sender identifiers before handling a message. Group events cannot complete an individual proof. Verification drafts must be exact, current, and unforwarded.
- A verified visible sender can complete the original challenge by sending its exact draft. A hidden sender can reserve one contact prompt for that challenge. Later drafts cannot rebind the challenge or clear a different challenge’s binding. The database stores keyed digests of the BSUID and provider message IDs.
- An official contact event needs `origin=contact_request`, a single unambiguous WhatsApp number and a fresh event timestamp. Normally the card's structured `wa_id` must agree with any displayed phone and any observed sender number. Forwarded, manual and contradictory cards cannot change proof state.
- A genuine v27.0 self-share also contained `vcard`. Ignore its contents. When this field is present or the structured phone lacks `wa_id`, require exactly one structured number, a signed sender phone and BSUID, and one envelope sender confirming both identifiers. The number must agree with the signed sender. A malformed `wa_id` cannot use the omitted-ID branch. Matching a card alone never proves control.
- When Meta supplies the original request WAMID in `context.id`, the WAMID and same BSUID select the exact challenge. The database atomically deduplicates the event and records the matched, mismatched or exhausted outcome. A temporarily in-flight prompt can yield HTTP 503 so Meta retries without losing the event.
- Meta’s published contact example omits `context.id`. A transaction takes a per-sender advisory lock shared with prompt reservation. An unreferenced native self-share needs exactly one eligible accepted prompt with a stored outbound digest, the same BSUID, a timestamp within the prompt window and a matching WhatsApp number. Overlap at the event second or at delivery blocks inference. A supplied but unrelated ID never falls back to this path. The atomic update rechecks the selected prompt digest, sender, attempts, live state and expiry. No original draft needs to be sent again.
- A visible number in only one sender field can trigger a request when the BSUID is corroborated. It cannot prove ownership and a conflicting number on a share vetoes proof. Never infer a username from a BSUID. Keep the existing Firebase UID and verified phone as the account identifiers.
- Flutter checks authenticated session status on resume. The sharing screen has Open WhatsApp and Check Verification. Existing `CONTACT_RECEIVED` sessions from the previous release retain their compatibility action. The current contact transaction moves directly to a definitive result.
- Check the private `/monitoring/whatsapp` booleans separately. `verificationConfigured` tests inbound configuration. `contactRequestsConfigured` and `verificationRepliesConfigured` require a messaging token, Graph version, phone ID and the corresponding flags. A true value cannot confirm acceptance or delivery. The request flag is opt-in. Set `WHATSAPP_CONTACT_REQUESTS_ENABLED=true` only with a validated messaging credential. Meta controls the localized system button. The application locale selects request and success text.
- If Meta declines or does not support the prompt, the app can resend from a WhatsApp account that exposes the expected number or start over. The service never sends a verification request to the unverified app-entered number as a fallback. There is no independent SMS provider configured.
- Flutter polls the attested, credential-bound status endpoint and refreshes on foreground resume. It restores the active challenge from secure storage. The application consumes verified proof once in the existing signup, recovery, phone-change or deletion action. Verification responses and challenge credentials use `Cache-Control: no-store`.

The applied `20261227000000_whatsapp_bsuid_contact_verification` migration stores transient verification metadata on `whatsapp_challenges`. Normal challenge cleanup removes proof rows after the 24-hour expiry grace period and deduplication events after eight days. The production hotfix uses the existing migration unchanged.

```mermaid
stateDiagram-v2
    [*] --> WaitingForMessage
    WaitingForMessage --> WaitingForContact: Valid draft, BSUID only
    WaitingForMessage --> Verified: Matching visible sender
    WaitingForMessage --> Mismatch: Wrong visible sender
    WaitingForContact --> Verified: Matching self-share with exact reference or sole eligible prompt
    WaitingForContact --> WaitingForContact: Ambiguous or invalid contact
    ContactReceived: Legacy pending self-share
    WaitingForContact --> Mismatch: Bound request and mismatched number
    ContactReceived --> Verified: Exact draft from matching visible sender
    WaitingForContact --> Verified: Exact draft from matching visible sender
    Mismatch --> Verified: Correct retry with remaining attempts
    Mismatch --> Failed: Attempt limit reached
    WaitingForMessage --> Expired
    WaitingForContact --> Expired
    ContactReceived --> Expired
    Mismatch --> Expired
    Verified --> Expired: Proof unused
    WaitingForMessage --> Cancelled
    WaitingForContact --> Cancelled
    ContactReceived --> Cancelled
    Mismatch --> Cancelled
    Verified --> Cancelled: Proof unused
    Verified --> Consumed: Account action with matching proof
    Consumed --> [*]
    Expired --> [*]
    Failed --> [*]
    Cancelled --> [*]
```

```mermaid
sequenceDiagram
    actor User
    participant Flutter
    participant API as Oracle API
    participant DB as PostgreSQL
    participant Meta as WhatsApp Cloud API
    User->>Flutter: Enter expected phone and choose WhatsApp
    Flutter->>API: Create attested session
    API->>DB: Store challenge and credential digest with expiry
    API-->>Flutter: Return private credential and WhatsApp draft URL
    Flutter->>User: Open official WhatsApp chat
    User->>Meta: Send the exact draft
    Meta->>API: Signed messages webhook
    API->>DB: Claim delivery and match active challenge
    alt Expected phone is visible
        API->>DB: Verify the challenge
    else BSUID only
        API->>DB: Reserve contact prompt for the sender and session
        API->>Meta: Interactive request_contact_info addressed to BSUID
        Meta-->>API: Outbound WAMID
        API->>DB: Save the request digest
        Meta-->>User: Native Share Contact Info prompt
        User->>Meta: Approve self-contact share
        Meta->>API: Signed contacts webhook
        alt Exact reference or unique unreferenced prompt, same sender and number
            API->>DB: Claim inbound WAMID and atomically verify original challenge
        else Overlapping prompts without a reply reference
            API->>DB: Reject ambiguous event and leave proof unchanged
        else Invalid, mismatched, or expired
            API->>DB: Reject proof or record a bound mismatch
        end
    end
    opt The database recorded VERIFIED
        API-->>Meta: Localized confirmation if messaging is configured
        Flutter->>API: Check private status on resume
        API-->>Flutter: Verified
        Flutter->>API: Submit proof for original purpose
        API->>DB: Consume proof once
    end
```
