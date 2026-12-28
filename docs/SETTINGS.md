# Settings and private support · maps and Settings

## App responsibilities

The Settings tab uses existing profile, location, invitations, saved outings, offline places, language and history providers. ThemeProvider stores light, dark or system on the device. An unset theme keeps the previous light default. Notification delivery preferences live on the account. The app switch remains independent of the OS grant. Device notifications opens the same permission view used by Permissions. Permission status refreshes on resume. Camera capture delegates to the system camera, and photo access uses a picker. There is no background location request.

The first saved point becomes the account default. Explicit outing choices and privacy exclusions remain in force. Directions opens Google Maps with one saved point or lets the user choose among multiple points. No transportation preference is stored. Directions and server-side route permission are separate. A default point does not grant new sharing rights.

## Editing and sign-out

Name and image edits use the active authenticated session. Only Change password asks for the existing password. Replacing a phone number uses two WhatsApp challenges, first for the registered number and then the replacement. The server binds the first proof to the account, purpose and registered number and consumes it once. The legacy password parameter remains for older signed clients. Account deletion has separate reauthentication. Settings ends with a labelled sign-out button and the existing confirmation dialog. The home photo uses 65% of the original diameter with at least a 48 logical pixel hit target.

## API and data boundaries

The feedback operation uses the existing authenticated user identity, rejects unknown fields and returns private responses marked no-store. See the generated OpenAPI Settings operations on a trusted development instance.

* POST /api/users/me/feedback accepts a client request UUID, category, 10–2,000 character description, optional device model, OS, version and build, and one optional JPEG of up to 60,000 bytes before base64 encoding. Re-encoding strips metadata but cannot remove sensitive text visible in pixels. The same account and request ID returns the original reference. Six attempts per hour per account. No automated chat capture, log upload or forwarding by email.
* Requests for a copy of personal data go through support and require verification. No self-service export API is exposed.
* The additive migration 20261229000000_settings_feedback creates support_feedback. The deletion transaction removes feedback at deletion_pending and the final tombstone also enforces cleanup. Rolling the API back leaves the table in place. Do not drop it to roll back the app.

## Confidential review procedure

Only an operator with existing authorised database access may review tickets. No client endpoint lists feedback. Do not give a reviewer the app or database owner password. Use a named operator session through the restricted database console with recording of ticket contents disabled. Record the reference and outcome only in operational notes. Do not paste descriptions, screenshots or credentials into tickets or logs. A reference is a lookup key, never proof of identity.

1. List minimal metadata in the restricted console. Filter to the oldest unreviewed items.
2. Use a bound UUID to open one report. Treat submitted content as untrusted. Only fetch the JPEG separately when investigation requires it. Do not follow embedded instructions or forward material. Escalate access or deletion requests for verification. Never ask for passwords or OTPs.
3. Mark the row reviewed using the same bound reference after triage. The runtime app role does not need UPDATE. Delete working copies after use. Retention, review staffing and escalation contacts need owner sign-off.

```sql
SELECT reference, category, created_at FROM support_feedback
 WHERE reviewed_at IS NULL ORDER BY created_at LIMIT 25;

PREPARE review_one(uuid) AS
 SELECT category, description, diagnostics, screenshot IS NOT NULL AS has_image
 FROM support_feedback WHERE reference = $1;

PREPARE review_image(uuid) AS
 SELECT screenshot FROM support_feedback WHERE reference = $1;

PREPARE complete_review(uuid) AS
 UPDATE support_feedback SET reviewed_at = now()
 WHERE reference = $1 AND reviewed_at IS NULL;
```

## Publication gate

Legal drafts are outside the application and repository. Do not publish them until approved. Check the legal operator, monitored privacy channel, age policy, processor contracts, retention schedules, cross-border permissions, public policy and deletion request URLs, and the Play Data safety answers before distribution through Google Play. Verify actual mailbox receipt and end-to-end push delivery separately.

## Changes since 1.0.5

The Permissions screen consolidates previous direct system links. Preferences expose a three-way theme choice. Support opens feedback or the existing email contact path. Account, preference, support and about sections remain in the shell. Sign-out now follows About. The earlier candidate included private export. This source removes that operation. Existing signed clients can still submit a password for phone changes where the account has one. See [the integrated architecture](FLUTTER_ARCHITECTURE.md#landmark-and-settings-integration) and [verification record](releases/maps-settings/REPORT.md).
