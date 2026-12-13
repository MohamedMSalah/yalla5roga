# REST and realtime authorization matrix

The [method inventory](../../backend/src/middleware/route-policy.ts) ties every registered REST operation to a session rule. This table states the required resource decisions. A session gate cannot prove a database predicate. See the [assessment](SECURITY_HARDENING_2026_12.md) for evidence and outstanding work.

Use 401 for absent or invalid identity, the same 404 response for invisible and absent private objects, 403 for a disallowed action on a visible resource, and 429 with Retry-After for exhausted HTTP budgets. Preserve successful 2xx contracts. Compare response bodies, headers and query paths on each denied pair before certifying parity.

| Policy | Required decision | Operations |
|---|---|---:|
| entry | Login, signup or recovery proof. Apply credential or recovery quotas before expensive work. | 5 |
| credential | Active account plus its current password. Never accept a target UID. | 2 |
| self | Current account only. Bind nested IDs to their parent. For geocoding and review safety commands scope requests to the caller. | 54 |
| personal | Only the caller’s own data. Require participation for routes, origins and reminders, and a visible venue for ratings. | 16 |
| bootstrap | Verified, eligible Firebase identity. Only sync and current profile can admit an unprovisioned account. | 2 |
| erasure | Same identity plus the established recent proof or the narrowly scoped idempotent deletion replay. | 2 |
| directory | Active account. Return a directory summary for others and private fields only for self. Apply lookup limits. | 2 |
| catalog | Public venue, geography or capability data only. Optional account context can narrow review visibility. | 19 |
| meetup | Current eligible group or outing participant. Check session, action, consent version and input revision before each use. Only authorized managers can perform administrative actions. | 20 |
| selfGroup | Current group member acting on their own override. | 3 |
| group | Only visible groups and their permitted roster. Preserve invitation-specific views separately. | 4 |
| create | Verified creator. Authorize linked groups, guests and media independently. | 2 |
| groupAdmin | Group owner or explicit delegated permission. Recheck target association and lifecycle. | 5 |
| district | Current members of the same group. Return an approved district or no data. | 1 |
| membership | Owner acting on an eligible membership or permitted self-leave. Protect the last owner. | 1 |
| invitee | Target recipient only. Check the matching pending invitation and expiration at decision time. | 5 |
| participant | Eligible outing audience, restricted invitation preview where allowed. Filter roster and ballot projections. | 8 |
| organizer | Eligible organizer or action-specific delegate under the current outing state. Validate each child ID against the outing. | 11 |
| participation | Eligible participant writing only their own view, attendance or arrival. | 3 |
| ballot | Eligible voter under the active round and deadline. Read only visible ballot state. Mutate only the caller’s ballot. | 5 |
| chat | Current authorized participant. Enforce conversation state, message authorship for edits and own read cursor. | 5 |
| curator | Server-authorized curator or moderation role. Validate child ownership and permitted action. | 15 |
| inbox | Recipient only. Scope every cursor, read mutation, preference and native payload by recipient. | 7 |
| mock | Development mock storage only. Check scoped capability. Never register in production. | 2 |
| assetRead | Public asset or authorized owner or eligible recipient. Resolve every batch item separately. Limit signed URL life. | 2 |
| assetWrite | Owner or authorized uploader. Check purpose, linked resource, object and upload lifecycle. | 3 |

## Realtime and background work

| Operation | Required decision |
|---|---|
| Connect and reconnect | Verify Firebase session and staged App Check. Derive the user room from the verified identity. |
| Chat join, messages and reads | Validate outing ID. Recheck participant status for publication. Intersect commit recipients with current membership. Drop removed recipients. |
| Group subscriptions and broadcasts | Authorize group membership, invalidate late joins and remove revoked subscriptions. |
| Reconciliation | Bound request volume, scope replay by user and emit identifiers only for permitted changes. |
| Meetup subscriptions and progress | Reauthorize session membership. Return stage and permitted shared state. Omit other users’ routes and origins unless independently authorized. |
| Notifications | Resolve current recipient and permitted payload again before delivery. Ignore stale, mismatched or deleted accounts. |
| Routing, cleanup and backup | Use separate scoped service grants. Privilege separation remains a rollout requirement. |

## Registered HTTP operations

The table includes the two development mock routes. Adding a route requires updating the policy inventory and the coverage test.

| Method | Template | Policy |
|---|---|---|
| POST | `/api/auth/login` | entry |
| POST | `/api/auth/signup` | entry |
| POST | `/api/auth/recovery/start` | entry |
| POST | `/api/auth/recovery/verify` | entry |
| POST | `/api/auth/recovery/reset` | entry |
| POST | `/api/auth/change-password` | credential |
| POST | `/api/auth/verify-password` | credential |
| GET | `/api/users/me/departure-reminder-preferences` | self |
| PATCH | `/api/users/me/departure-reminder-preferences` | self |
| POST | `/api/users/cuser/fcm-token` | self |
| DELETE | `/api/users/cuser/fcm-token` | self |
| DELETE | `/api/users/cuser/fcm-token/:token` | self |
| GET | `/api/users/cuser/locations` | self |
| POST | `/api/users/cuser/locations` | self |
| PUT | `/api/users/cuser/locations/default` | self |
| GET | `/api/users/cuser/locations/:locationId` | self |
| PATCH | `/api/users/cuser/locations/:locationId` | self |
| DELETE | `/api/users/cuser/locations/:locationId` | self |
| GET | `/api/users/me/saved-locations` | self |
| POST | `/api/users/me/saved-locations` | self |
| GET | `/api/users/me/saved-locations/:id` | self |
| PATCH | `/api/users/me/saved-locations/:id` | self |
| DELETE | `/api/users/me/saved-locations/:id` | self |
| GET | `/api/users/me/default-starting-location` | self |
| PUT | `/api/users/me/default-starting-location` | self |
| DELETE | `/api/users/me/default-starting-location` | self |
| GET | `/api/users/cuser/location-preferences` | self |
| PATCH | `/api/users/cuser/location-preferences` | self |
| PUT | `/api/users/cuser/location-preferences/privacy` | self |
| PUT | `/api/users/cuser/location-preferences/transportation` | self |
| PUT | `/api/users/cuser/location-preferences/private-routing` | self |
| GET | `/api/users/cuser/location-preferences/private-routing/excluded-groups` | self |
| PUT | `/api/users/cuser/location-preferences/private-routing/excluded-groups/:groupId` | self |
| DELETE | `/api/users/cuser/location-preferences/private-routing/excluded-groups/:groupId` | self |
| GET | `/api/users/cuser/group-location-privacy` | self |
| GET | `/api/users/me/location-privacy` | self |
| PATCH | `/api/users/me/location-privacy` | self |
| PUT | `/api/users/me/location-consent` | self |
| DELETE | `/api/users/me/location-consent` | self |
| GET | `/api/users/me/location-consent/excluded-groups` | self |
| PUT | `/api/users/me/location-consent/excluded-groups/:groupId` | self |
| DELETE | `/api/users/me/location-consent/excluded-groups/:groupId` | self |
| GET | `/api/users/me/transportation-preferences` | self |
| PATCH | `/api/users/me/transportation-preferences` | self |
| PATCH | `/api/users/cuser` | self |
| GET | `/api/outings/drafts` | self |
| POST | `/api/outings/drafts` | self |
| PATCH | `/api/outings/drafts/:id` | self |
| DELETE | `/api/outings/drafts/:id` | self |
| GET | `/api/outings/saved` | self |
| POST | `/api/outings/:id/save` | self |
| DELETE | `/api/outings/:id/save` | self |
| GET | `/api/places/saved` | self |
| POST | `/api/places/:id/save` | self |
| PATCH | `/api/places/:id/save` | self |
| DELETE | `/api/places/:id/save` | self |
| POST | `/api/places/geocoding` | self |
| GET | `/api/places/review-blocks` | self |
| DELETE | `/api/places/review-blocks/:id` | self |
| POST | `/api/places/:placeId/reviews/:reviewId/report` | self |
| PUT | `/api/places/:placeId/reviews/:reviewId/block` | self |
| GET | `/api/outings/:outingId/my-departure-reminder` | personal |
| PUT | `/api/outings/:outingId/my-departure-reminder` | personal |
| DELETE | `/api/outings/:outingId/my-departure-reminder` | personal |
| GET | `/api/smart-meetups/:sessionId/recommendations/:placeId/my-route` | personal |
| GET | `/api/outings/:outingId/my-route` | personal |
| GET | `/api/smart-meetups/:sessionId/recommendations/:placeId/transportation` | personal |
| GET | `/api/smart-meetups/:sessionId/my-starting-location` | personal |
| PUT | `/api/smart-meetups/:sessionId/my-starting-location` | personal |
| DELETE | `/api/smart-meetups/:sessionId/my-starting-location` | personal |
| GET | `/api/outings/:outingId/my-starting-location` | personal |
| PUT | `/api/outings/:outingId/my-starting-location` | personal |
| DELETE | `/api/outings/:outingId/my-starting-location` | personal |
| GET | `/api/places/:placeId/my-rating` | personal |
| PUT | `/api/places/:placeId/my-rating` | personal |
| PATCH | `/api/places/:placeId/my-rating` | personal |
| DELETE | `/api/places/:placeId/my-rating` | personal |
| POST | `/api/users/sync` | bootstrap |
| GET | `/api/users/cuser` | bootstrap |
| DELETE | `/api/users/cuser` | erasure |
| DELETE | `/api/users/:id` | erasure |
| GET | `/api/users` | directory |
| GET | `/api/users/:id` | directory |
| GET | `/api/routing/capabilities` | catalog |
| GET | `/api/place-brands/:id/branches` | catalog |
| GET | `/api/place-brands/:id` | catalog |
| GET | `/api/places/geojson` | catalog |
| GET | `/api/places/recommendations` | catalog |
| GET | `/api/places/licenses` | catalog |
| GET | `/api/places/categories` | catalog |
| GET | `/api/places/vibes` | catalog |
| GET | `/api/places/geography` | catalog |
| GET | `/api/places/version` | catalog |
| GET | `/api/places/changes` | catalog |
| GET | `/api/places/:placeId/ratings` | catalog |
| GET | `/api/places/:placeId/reviews` | catalog |
| GET | `/api/places/nearby` | catalog |
| GET | `/api/places` | catalog |
| GET | `/api/places/:id` | catalog |
| GET | `/api/places/:id/hours` | catalog |
| GET | `/api/places/:id/images` | catalog |
| GET | `/api/places/:id/prices` | catalog |
| POST | `/api/groups/:groupId/smart-meetup` | meetup |
| GET | `/api/smart-meetups/filter-options` | meetup |
| GET | `/api/smart-meetups/:sessionId/results` | meetup |
| POST | `/api/smart-meetups/:sessionId/searches` | meetup |
| GET | `/api/smart-meetups/:sessionId/searches/current` | meetup |
| POST | `/api/smart-meetups/:sessionId/searches/restart` | meetup |
| GET | `/api/smart-meetups/:sessionId/searches/:searchId` | meetup |
| GET | `/api/smart-meetups/:sessionId/searches/:searchId/results` | meetup |
| POST | `/api/smart-meetups/:sessionId/searches/:searchId/more` | meetup |
| POST | `/api/smart-meetups/:sessionId/searches/:searchId/cancel` | meetup |
| POST | `/api/smart-meetups/:sessionId/calculate` | meetup |
| GET | `/api/smart-meetups/:sessionId/calculations/:calculationId` | meetup |
| GET | `/api/smart-meetups/:sessionId` | meetup |
| GET | `/api/smart-meetups/:sessionId/readiness` | meetup |
| POST | `/api/smart-meetups/:sessionId/refresh` | meetup |
| GET | `/api/smart-meetups/:sessionId/preferences` | meetup |
| PUT | `/api/smart-meetups/:sessionId/preferences` | meetup |
| POST | `/api/smart-meetups/:sessionId/preferences/reset` | meetup |
| PATCH | `/api/smart-meetups/:sessionId/preferences` | meetup |
| DELETE | `/api/smart-meetups/:sessionId` | meetup |
| GET | `/api/groups/:groupId/cuser/location-privacy` | selfGroup |
| PUT | `/api/groups/:groupId/cuser/location-privacy` | selfGroup |
| DELETE | `/api/groups/:groupId/cuser/location-privacy` | selfGroup |
| GET | `/api/groups/cuser` | group |
| GET | `/api/groups` | group |
| GET | `/api/groups/:id` | group |
| GET | `/api/groups/:id/members` | group |
| POST | `/api/groups` | create |
| POST | `/api/outings` | create |
| PATCH | `/api/groups/:id` | groupAdmin |
| DELETE | `/api/groups/:id` | groupAdmin |
| DELETE | `/api/groups/:id/pending-memberships/:invitationId` | groupAdmin |
| POST | `/api/groups/:id/invitations` | groupAdmin |
| POST | `/api/groups/:id/members` | groupAdmin |
| GET | `/api/groups/:groupId/members/:userId/starting-location-area` | district |
| DELETE | `/api/groups/:id/members/:userId` | membership |
| GET | `/api/invitations` | invitee |
| POST | `/api/invitations/:invitationId/accept` | invitee |
| POST | `/api/invitations/:invitationId/decline` | invitee |
| POST | `/api/outings/:id/invitations/accept` | invitee |
| POST | `/api/outings/:id/invitations/decline` | invitee |
| GET | `/api/outings/cuser` | participant |
| GET | `/api/outings` | participant |
| GET | `/api/outings/:id` | participant |
| GET | `/api/outings/:id/attendance` | participant |
| GET | `/api/outings/:id/guests` | participant |
| GET | `/api/outings/:id/arrivals` | participant |
| GET | `/api/outings/:id/vote-options` | participant |
| GET | `/api/outings/:id/voting-state` | participant |
| POST | `/api/outings/:id/cancel` | organizer |
| PATCH | `/api/outings/:id` | organizer |
| DELETE | `/api/outings/:id` | organizer |
| POST | `/api/outings/:id/guests` | organizer |
| DELETE | `/api/outings/:id/guests/:userId` | organizer |
| POST | `/api/outings/:id/vote-options` | organizer |
| PUT | `/api/outings/:id/vote-options` | organizer |
| DELETE | `/api/outings/:id/vote-options/:optionId` | organizer |
| POST | `/api/outings/:id/tie-break` | organizer |
| PUT | `/api/outings/:id/confirmed-venue` | organizer |
| POST | `/api/outings/:id/voting/revote` | organizer |
| PATCH | `/api/outings/:id/activity-view` | participation |
| PUT | `/api/outings/:id/attendance` | participation |
| PUT | `/api/outings/:id/arrivals/self` | participation |
| GET | `/api/outings/:id/votes` | ballot |
| PUT | `/api/outings/:id/votes` | ballot |
| POST | `/api/outings/:id/votes` | ballot |
| DELETE | `/api/outings/:id/votes` | ballot |
| DELETE | `/api/outings/:id/votes/:optionId` | ballot |
| GET | `/api/outings/:outingId/messages` | chat |
| POST | `/api/outings/:outingId/messages` | chat |
| PATCH | `/api/outings/:outingId/read` | chat |
| PATCH | `/api/outings/:outingId/messages/:messageId` | chat |
| DELETE | `/api/outings/:outingId/messages/:messageId` | chat |
| GET | `/api/places/sync/status` | curator |
| GET | `/api/places/sync/history` | curator |
| POST | `/api/places/sync` | curator |
| GET | `/api/places/review-reports` | curator |
| PATCH | `/api/places/review-reports/:id/dismiss` | curator |
| PATCH | `/api/places/:placeId/reviews/:reviewId/moderation` | curator |
| POST | `/api/places` | curator |
| PATCH | `/api/places/:id` | curator |
| DELETE | `/api/places/:id` | curator |
| PUT | `/api/places/:id/hours` | curator |
| DELETE | `/api/places/:id/hours/:hourId` | curator |
| POST | `/api/places/:id/images` | curator |
| DELETE | `/api/places/:id/images/:imageId` | curator |
| POST | `/api/places/:id/prices` | curator |
| DELETE | `/api/places/:id/prices/:priceId` | curator |
| GET | `/api/notifications` | inbox |
| GET | `/api/notifications/sync` | inbox |
| PATCH | `/api/notifications/read` | inbox |
| GET | `/api/notifications/preferences` | inbox |
| PATCH | `/api/notifications/preferences` | inbox |
| GET | `/api/notifications/:id/system-payload` | inbox |
| PATCH | `/api/notifications/:id/read` | inbox |
| PUT | `/api/media/mock-upload/:key` | mock |
| GET | `/api/media/mock-download/:key` | mock |
| POST | `/api/media/signed-urls` | assetRead |
| GET | `/api/media/:id/url` | assetRead |
| POST | `/api/media/upload-url` | assetWrite |
| POST | `/api/media/:id/confirm` | assetWrite |
| DELETE | `/api/media/:id` | assetWrite |
