# Anonymous HTTP samples on isolated loopback

Each operation received one empty request with synthetic UUIDs. Times include client overhead. DB counts are Prisma calls. Repeat counts distinct operation labels invoked three or more times. A repeated label alone does not establish redundant SQL.

Status checks the declared HTTP code. Body checks the returned example against the repository schema assertions where a schema exists. Authenticated success, mutation, cross-account, pagination and complete validation coverage remain NOT TESTED by this sweep.

|Method|Path|Declared security|Body defined|HTTP|ms|DB|Repeat|Status|Body|
|---|---|---|---|---|---|---|---|---|---|
|GET|/|public|no|200|9.65|0|0|PASS|PASS|
|GET|/health|public|no|200|63.31|1|0|PASS|PASS|
|GET|/health/infrastructure|public|no|404|6.33|0|0|PASS|NOT TESTED|
|POST|/api/users/sync|bearerAuth|yes|401|6.56|0|0|PASS|PASS|
|GET|/api/users/cuser|bearerAuth|no|401|2.70|0|0|PASS|PASS|
|PATCH|/api/users/cuser|bearerAuth|yes|401|2.41|0|0|PASS|PASS|
|DELETE|/api/users/cuser|bearerAuth|yes|401|2.45|0|0|PASS|PASS|
|GET|/api/users|bearerAuth|no|401|2.45|0|0|PASS|PASS|
|GET|/api/users/{id}|bearerAuth|no|401|2.56|0|0|PASS|PASS|
|DELETE|/api/users/{id}|bearerAuth|yes|401|2.99|0|0|PASS|PASS|
|POST|/api/users/cuser/fcm-token|bearerAuth|yes|401|2.55|0|0|PASS|PASS|
|DELETE|/api/users/cuser/fcm-token|bearerAuth|yes|401|3.47|0|0|PASS|PASS|
|DELETE|/api/users/cuser/fcm-token/{token}|bearerAuth|no|401|2.26|0|0|PASS|PASS|
|GET|/api/places/saved|bearerAuth|no|401|3.21|0|0|PASS|PASS|
|POST|/api/places/{id}/save|bearerAuth|no|401|2.93|0|0|PASS|PASS|
|DELETE|/api/places/{id}/save|bearerAuth|no|401|3.54|0|0|PASS|PASS|
|PATCH|/api/places/{id}/save|bearerAuth|yes|401|3.95|0|0|PASS|PASS|
|POST|/api/places/geocoding|bearerAuth|yes|401|2.53|0|0|PASS|PASS|
|GET|/api/places/nearby|public|no|400|8.52|0|0|PASS|PASS|
|GET|/api/places|public|no|200|92.89|1|0|PASS|PASS|
|POST|/api/places|bearerAuth|yes|401|2.68|0|0|PASS|PASS|
|GET|/api/places/{id}|public|no|404|47.20|1|0|PASS|PASS|
|PATCH|/api/places/{id}|bearerAuth|yes|401|2.99|0|0|PASS|PASS|
|DELETE|/api/places/{id}|bearerAuth|no|401|2.98|0|0|PASS|PASS|
|GET|/api/places/{id}/hours|public|no|404|11.24|1|0|PASS|PASS|
|PUT|/api/places/{id}/hours|bearerAuth|yes|401|2.96|0|0|PASS|PASS|
|DELETE|/api/places/{id}/hours/{hourId}|bearerAuth|no|401|3.77|0|0|PASS|PASS|
|GET|/api/places/{id}/images|public|no|404|8.19|1|0|PASS|PASS|
|POST|/api/places/{id}/images|bearerAuth|yes|401|2.75|0|0|PASS|PASS|
|DELETE|/api/places/{id}/images/{imageId}|bearerAuth|no|401|2.92|0|0|PASS|PASS|
|GET|/api/places/{id}/prices|public|no|404|5.78|1|0|PASS|PASS|
|POST|/api/places/{id}/prices|bearerAuth|yes|401|3.26|0|0|PASS|PASS|
|DELETE|/api/places/{id}/prices/{priceId}|bearerAuth|no|401|1.68|0|0|PASS|PASS|
|GET|/api/outings/{id}/vote-options|bearerAuth|no|401|1.94|0|0|PASS|PASS|
|POST|/api/outings/{id}/vote-options|bearerAuth|yes|401|2.02|0|0|PASS|PASS|
|PUT|/api/outings/{id}/vote-options|bearerAuth|yes|401|3.07|0|0|PASS|PASS|
|DELETE|/api/outings/{id}/vote-options/{optionId}|bearerAuth|no|401|2.82|0|0|PASS|PASS|
|PUT|/api/outings/{id}/votes|bearerAuth|yes|401|4.20|0|0|PASS|PASS|
|GET|/api/outings/{id}/votes|bearerAuth|no|401|2.20|0|0|PASS|PASS|
|POST|/api/outings/{id}/votes|bearerAuth|yes|401|2.79|0|0|PASS|PASS|
|DELETE|/api/outings/{id}/votes|bearerAuth|no|401|2.55|0|0|PASS|PASS|
|DELETE|/api/outings/{id}/votes/{optionId}|bearerAuth|no|401|2.42|0|0|PASS|PASS|
|GET|/api/outings/{id}/voting-state|bearerAuth|no|401|2.55|0|0|PASS|PASS|
|POST|/api/outings/{id}/tie-break|bearerAuth|yes|401|2.42|0|0|PASS|PASS|
|PUT|/api/outings/{id}/confirmed-venue|bearerAuth|yes|401|2.66|0|0|PASS|PASS|
|POST|/api/outings/{id}/voting/revote|bearerAuth|yes|401|2.63|0|0|PASS|PASS|
|GET|/api/outings/saved|bearerAuth|no|401|2.70|0|0|PASS|PASS|
|POST|/api/outings/{id}/save|bearerAuth|no|401|10.30|0|0|PASS|PASS|
|DELETE|/api/outings/{id}/save|bearerAuth|no|401|5.19|0|0|PASS|PASS|
|GET|/api/outings/{id}/attendance|bearerAuth|no|401|4.79|0|0|PASS|PASS|
|PUT|/api/outings/{id}/attendance|bearerAuth|yes|401|3.76|0|0|PASS|PASS|
|GET|/api/outings/{id}/guests|bearerAuth|no|401|3.50|0|0|PASS|PASS|
|POST|/api/outings/{id}/guests|bearerAuth|yes|401|2.41|0|0|PASS|PASS|
|DELETE|/api/outings/{id}/guests/{userId}|bearerAuth|no|401|2.23|0|0|PASS|PASS|
|POST|/api/outings/{id}/invitations/accept|bearerAuth|no|401|3.24|0|0|PASS|PASS|
|POST|/api/outings/{id}/invitations/decline|bearerAuth|no|401|3.38|0|0|PASS|PASS|
|GET|/api/outings/{id}/arrivals|bearerAuth|no|401|2.08|0|0|PASS|PASS|
|PUT|/api/outings/{id}/arrivals/self|bearerAuth|yes|401|2.89|0|0|PASS|PASS|
|GET|/api/outings/drafts|bearerAuth|no|401|1.87|0|0|PASS|PASS|
|POST|/api/outings/drafts|bearerAuth|yes|401|2.05|0|0|PASS|PASS|
|PATCH|/api/outings/drafts/{id}|bearerAuth|yes|401|3.51|0|0|PASS|PASS|
|DELETE|/api/outings/drafts/{id}|bearerAuth|no|401|4.34|0|0|PASS|PASS|
|GET|/api/outings/cuser|bearerAuth|no|401|2.21|0|0|PASS|PASS|
|GET|/api/outings|bearerAuth|no|401|3.09|0|0|PASS|PASS|
|POST|/api/outings|bearerAuth|yes|401|2.74|0|0|PASS|PASS|
|POST|/api/outings/{id}/cancel|bearerAuth|no|401|2.83|0|0|PASS|PASS|
|GET|/api/outings/{id}|bearerAuth|no|401|2.40|0|0|PASS|PASS|
|PATCH|/api/outings/{id}|bearerAuth|yes|401|3.58|0|0|PASS|PASS|
|DELETE|/api/outings/{id}|bearerAuth|no|401|2.40|0|0|PASS|PASS|
|PATCH|/api/outings/{id}/activity-view|bearerAuth|yes|401|2.28|0|0|PASS|PASS|
|GET|/api/outings/{outingId}/messages|bearerAuth|no|401|2.01|0|0|PASS|PASS|
|POST|/api/outings/{outingId}/messages|bearerAuth|yes|401|3.78|0|0|PASS|PASS|
|PATCH|/api/outings/{outingId}/read|bearerAuth|yes|401|2.62|0|0|PASS|PASS|
|PATCH|/api/outings/{outingId}/messages/{messageId}|bearerAuth|yes|401|3.39|0|0|PASS|PASS|
|DELETE|/api/outings/{outingId}/messages/{messageId}|bearerAuth|no|401|2.39|0|0|PASS|PASS|
|GET|/api/notifications|bearerAuth|no|401|2.57|0|0|PASS|PASS|
|GET|/api/notifications/sync|bearerAuth|no|401|1.89|0|0|PASS|PASS|
|PATCH|/api/notifications/read|bearerAuth|yes|401|3.62|0|0|PASS|PASS|
|PATCH|/api/notifications/{id}/read|bearerAuth|no|401|2.88|0|0|PASS|PASS|
|GET|/api/notifications/preferences|bearerAuth|no|401|3.21|0|0|PASS|PASS|
|PATCH|/api/notifications/preferences|bearerAuth|yes|401|1.61|0|0|PASS|PASS|
|GET|/api/notifications/{id}/system-payload|bearerAuth|no|401|1.77|0|0|PASS|PASS|
|POST|/api/media/upload-url|bearerAuth|yes|401|1.59|0|0|PASS|PASS|
|POST|/api/media/signed-urls|public or bearerAuth|yes|400|4.67|0|0|PASS|PASS|
|POST|/api/media/{id}/confirm|bearerAuth|no|401|1.97|0|0|PASS|PASS|
|GET|/api/media/{id}/url|public or bearerAuth|no|404|16.34|1|0|PASS|PASS|
|DELETE|/api/media/{id}|bearerAuth|no|401|4.55|0|0|PASS|PASS|
|GET|/api/invitations|bearerAuth|no|401|2.46|0|0|PASS|PASS|
|POST|/api/invitations/{invitationId}/accept|bearerAuth|no|401|2.24|0|0|PASS|PASS|
|POST|/api/invitations/{invitationId}/decline|bearerAuth|no|401|1.99|0|0|PASS|PASS|
|GET|/api/groups/{id}/members|bearerAuth|no|401|2.89|0|0|PASS|PASS|
|POST|/api/groups/{id}/members|bearerAuth|yes|401|2.03|0|0|PASS|PASS|
|DELETE|/api/groups/{id}/members/{userId}|bearerAuth|no|401|3.20|0|0|PASS|PASS|
|POST|/api/groups/{id}/invitations|bearerAuth|yes|401|1.77|0|0|PASS|PASS|
|DELETE|/api/groups/{id}/pending-memberships/{invitationId}|bearerAuth|no|401|2.10|0|0|PASS|PASS|
|GET|/api/groups/cuser|bearerAuth|no|401|1.62|0|0|PASS|PASS|
|GET|/api/groups|bearerAuth|no|401|1.73|0|0|PASS|PASS|
|POST|/api/groups|bearerAuth|yes|401|3.25|0|0|PASS|PASS|
|GET|/api/groups/{id}|bearerAuth|no|401|2.65|0|0|PASS|PASS|
|PATCH|/api/groups/{id}|bearerAuth|yes|401|3.69|0|0|PASS|PASS|
|DELETE|/api/groups/{id}|bearerAuth|no|401|2.13|0|0|PASS|PASS|
|POST|/api/auth/login|public|yes|400|3.47|0|0|PASS|PASS|
|POST|/api/auth/signup|public|yes|400|4.18|0|0|PASS|PASS|
|POST|/api/auth/change-password|bearerAuth|yes|401|3.01|0|0|PASS|PASS|
|POST|/api/auth/verify-password|bearerAuth|yes|401|2.19|0|0|PASS|PASS|
|POST|/api/auth/recovery/start|public|yes|400|27.90|1|0|PASS|PASS|
|POST|/api/auth/recovery/verify|public|yes|400|26.01|1|0|PASS|PASS|
|POST|/api/auth/recovery/reset|public|yes|400|35.34|1|0|PASS|PASS|
|GET|/api/places/changes|public|no|200|39.44|4|0|PASS|PASS|
|GET|/api/places/recommendations|public|no|200|22.48|1|0|PASS|PASS|
|GET|/api/places/geojson|public|no|400|3.27|0|0|PASS|PASS|
|GET|/api/places/categories|public|no|200|8.37|1|0|PASS|PASS|
|GET|/api/places/vibes|public|no|200|7.85|1|0|PASS|PASS|
|GET|/api/places/geography|public|no|200|76.51|3|0|PASS|PASS|
|GET|/api/places/licenses|public|no|200|22.93|0|0|PASS|PASS|
|GET|/api/places/version|public|no|200|9.93|1|0|PASS|PASS|
|GET|/api/places/sync/status|bearerAuth|no|401|2.28|0|0|PASS|PASS|
|GET|/api/places/sync/history|bearerAuth|no|401|2.78|0|0|PASS|PASS|
|POST|/api/places/sync|bearerAuth|yes|401|2.54|0|0|PASS|PASS|
|GET|/api/place-brands/{id}|public|no|404|46.85|1|0|PASS|PASS|
|GET|/api/place-brands/{id}/branches|public|no|404|10.63|1|0|PASS|PASS|
|GET|/api/places/{placeId}/ratings|public|no|404|5.69|1|0|PASS|PASS|
|GET|/api/places/{placeId}/reviews|public or bearerAuth|no|404|7.55|1|0|PASS|PASS|
|GET|/api/places/{placeId}/my-rating|bearerAuth|no|401|2.15|0|0|PASS|PASS|
|PUT|/api/places/{placeId}/my-rating|bearerAuth|yes|401|1.88|0|0|PASS|PASS|
|PATCH|/api/places/{placeId}/my-rating|bearerAuth|yes|401|1.81|0|0|PASS|PASS|
|DELETE|/api/places/{placeId}/my-rating|bearerAuth|no|401|2.12|0|0|PASS|PASS|
|POST|/api/places/{placeId}/reviews/{reviewId}/report|bearerAuth|yes|401|2.91|0|0|PASS|PASS|
|PUT|/api/places/{placeId}/reviews/{reviewId}/block|bearerAuth|no|401|1.66|0|0|PASS|PASS|
|GET|/api/places/review-blocks|bearerAuth|no|401|1.64|0|0|PASS|PASS|
|DELETE|/api/places/review-blocks/{id}|bearerAuth|no|401|2.86|0|0|PASS|PASS|
|GET|/api/places/review-reports|bearerAuth|no|401|1.83|0|0|PASS|PASS|
|PATCH|/api/places/review-reports/{id}/dismiss|bearerAuth|no|401|1.75|0|0|PASS|PASS|
|PATCH|/api/places/{placeId}/reviews/{reviewId}/moderation|bearerAuth|yes|401|1.84|0|0|PASS|PASS|
|GET|/api/users/me/transportation-preferences|bearerAuth|no|401|2.38|0|0|PASS|PASS|
|PATCH|/api/users/me/transportation-preferences|bearerAuth|yes|401|2.59|0|0|PASS|PASS|
|GET|/api/routing/capabilities|public|no|200|5.02|0|0|PASS|PASS|
|GET|/api/users/cuser/locations|bearerAuth|no|401|2.28|0|0|PASS|PASS|
|POST|/api/users/cuser/locations|bearerAuth|yes|401|1.95|0|0|PASS|PASS|
|PUT|/api/users/cuser/locations/default|bearerAuth|yes|401|2.18|0|0|PASS|PASS|
|GET|/api/users/cuser/locations/{locationId}|bearerAuth|no|401|2.03|0|0|PASS|PASS|
|PATCH|/api/users/cuser/locations/{locationId}|bearerAuth|yes|401|2.33|0|0|PASS|PASS|
|DELETE|/api/users/cuser/locations/{locationId}|bearerAuth|no|401|2.11|0|0|PASS|PASS|
|GET|/api/users/me/saved-locations|bearerAuth|no|401|3.94|0|0|PASS|PASS|
|POST|/api/users/me/saved-locations|bearerAuth|yes|401|1.96|0|0|PASS|PASS|
|GET|/api/users/me/saved-locations/{id}|bearerAuth|no|401|2.08|0|0|PASS|PASS|
|PATCH|/api/users/me/saved-locations/{id}|bearerAuth|yes|401|2.05|0|0|PASS|PASS|
|DELETE|/api/users/me/saved-locations/{id}|bearerAuth|no|401|3.18|0|0|PASS|PASS|
|GET|/api/users/me/default-starting-location|bearerAuth|no|401|2.19|0|0|PASS|PASS|
|PUT|/api/users/me/default-starting-location|bearerAuth|yes|401|3.29|0|0|PASS|PASS|
|DELETE|/api/users/me/default-starting-location|bearerAuth|no|401|2.12|0|0|PASS|PASS|
|GET|/api/users/cuser/location-preferences|bearerAuth|no|401|1.94|0|0|PASS|PASS|
|PATCH|/api/users/cuser/location-preferences|bearerAuth|yes|401|2.28|0|0|PASS|PASS|
|PUT|/api/users/cuser/location-preferences/privacy|bearerAuth|yes|401|2.06|0|0|PASS|PASS|
|PUT|/api/users/cuser/location-preferences/transportation|bearerAuth|yes|401|1.63|0|0|PASS|PASS|
|PUT|/api/users/cuser/location-preferences/private-routing|bearerAuth|yes|401|1.43|0|0|PASS|PASS|
|GET|/api/users/cuser/group-location-privacy|bearerAuth|no|401|1.84|0|0|PASS|PASS|
|GET|/api/groups/{groupId}/cuser/location-privacy|bearerAuth|no|401|2.23|0|0|PASS|PASS|
|PUT|/api/groups/{groupId}/cuser/location-privacy|bearerAuth|yes|401|1.65|0|0|PASS|PASS|
|DELETE|/api/groups/{groupId}/cuser/location-privacy|bearerAuth|no|401|3.02|0|0|PASS|PASS|
|GET|/api/users/cuser/location-preferences/private-routing/excluded-groups|bearerAuth|no|401|1.65|0|0|PASS|PASS|
|PUT|/api/users/cuser/location-preferences/private-routing/excluded-groups/{groupId}|bearerAuth|no|401|1.81|0|0|PASS|PASS|
|DELETE|/api/users/cuser/location-preferences/private-routing/excluded-groups/{groupId}|bearerAuth|no|401|1.91|0|0|PASS|PASS|
|GET|/api/users/me/location-privacy|bearerAuth|no|401|2.42|0|0|PASS|PASS|
|PATCH|/api/users/me/location-privacy|bearerAuth|yes|401|2.32|0|0|PASS|PASS|
|PUT|/api/users/me/location-consent|bearerAuth|yes|401|2.52|0|0|PASS|PASS|
|DELETE|/api/users/me/location-consent|bearerAuth|no|401|3.40|0|0|PASS|PASS|
|GET|/api/users/me/location-consent/excluded-groups|bearerAuth|no|401|2.05|0|0|PASS|PASS|
|PUT|/api/users/me/location-consent/excluded-groups/{groupId}|bearerAuth|no|401|2.23|0|0|PASS|PASS|
|DELETE|/api/users/me/location-consent/excluded-groups/{groupId}|bearerAuth|no|401|3.13|0|0|PASS|PASS|
|GET|/api/groups/{groupId}/members/{userId}/starting-location-area|bearerAuth|no|401|3.30|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}/results|bearerAuth|no|401|2.34|0|0|PASS|PASS|
|POST|/api/smart-meetups/{sessionId}/calculate|bearerAuth|yes|401|3.34|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}/calculations/{calculationId}|bearerAuth|no|401|1.82|0|0|PASS|PASS|
|POST|/api/smart-meetups/{sessionId}/searches|bearerAuth|yes|401|2.06|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}/searches/current|bearerAuth|no|401|2.24|0|0|PASS|PASS|
|POST|/api/smart-meetups/{sessionId}/searches/restart|bearerAuth|yes|401|2.00|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}/searches/{searchId}|bearerAuth|no|401|2.24|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation|bearerAuth|no|401|1.72|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}/searches/{searchId}/results|bearerAuth|no|401|1.77|0|0|PASS|PASS|
|POST|/api/smart-meetups/{sessionId}/searches/{searchId}/more|bearerAuth|yes|401|1.85|0|0|PASS|PASS|
|POST|/api/smart-meetups/{sessionId}/searches/{searchId}/cancel|bearerAuth|yes|401|1.52|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}/my-starting-location|bearerAuth|no|401|1.82|0|0|PASS|PASS|
|PUT|/api/smart-meetups/{sessionId}/my-starting-location|bearerAuth|yes|401|1.95|0|0|PASS|PASS|
|DELETE|/api/smart-meetups/{sessionId}/my-starting-location|bearerAuth|no|401|2.41|0|0|PASS|PASS|
|GET|/api/outings/{outingId}/my-starting-location|bearerAuth|no|401|2.63|0|0|PASS|PASS|
|PUT|/api/outings/{outingId}/my-starting-location|bearerAuth|yes|401|3.66|0|0|PASS|PASS|
|DELETE|/api/outings/{outingId}/my-starting-location|bearerAuth|no|401|2.45|0|0|PASS|PASS|
|POST|/api/groups/{groupId}/smart-meetup|bearerAuth|yes|401|2.10|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}|bearerAuth|no|401|2.04|0|0|PASS|PASS|
|DELETE|/api/smart-meetups/{sessionId}|bearerAuth|no|401|2.14|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}/readiness|bearerAuth|no|401|2.36|0|0|PASS|PASS|
|POST|/api/smart-meetups/{sessionId}/refresh|bearerAuth|no|401|2.09|0|0|PASS|PASS|
|GET|/api/smart-meetups/filter-options|bearerAuth|no|401|2.27|0|0|PASS|PASS|
|GET|/api/smart-meetups/{sessionId}/preferences|bearerAuth|no|401|2.17|0|0|PASS|PASS|
|PUT|/api/smart-meetups/{sessionId}/preferences|bearerAuth|yes|401|1.87|0|0|PASS|PASS|
|PATCH|/api/smart-meetups/{sessionId}/preferences|bearerAuth|yes|401|2.45|0|0|PASS|PASS|
|POST|/api/smart-meetups/{sessionId}/preferences/reset|bearerAuth|no|401|3.21|0|0|PASS|PASS|
|GET|/api/outings/{outingId}/my-route|bearerAuth|no|401|2.78|0|0|PASS|NOT TESTED|
|GET|/api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route|bearerAuth|no|401|3.80|0|0|PASS|NOT TESTED|
|POST|/api/smart-meetups/{sessionId}/location-requests|bearerAuth|yes|401|3.04|0|0|PASS|NOT TESTED|
|GET|/api/users/me/departure-reminder-preferences|bearerAuth|no|401|2.65|0|0|PASS|NOT TESTED|
|PATCH|/api/users/me/departure-reminder-preferences|bearerAuth|yes|401|3.89|0|0|PASS|NOT TESTED|
|GET|/api/outings/{outingId}/my-departure-reminder|bearerAuth|no|401|3.58|0|0|PASS|NOT TESTED|
|PUT|/api/outings/{outingId}/my-departure-reminder|bearerAuth|no|401|4.12|0|0|PASS|NOT TESTED|
|DELETE|/api/outings/{outingId}/my-departure-reminder|bearerAuth|no|401|2.23|0|0|PASS|NOT TESTED|
|GET|/monitoring/whatsapp|monitoringToken|no|404|2.63|0|0|PASS|NOT TESTED|
|POST|/api/auth/whatsapp|public|yes|400|3.30|0|0|PASS|NOT TESTED|
|POST|/api/auth/whatsapp/status|public|yes|400|3.06|0|0|PASS|NOT TESTED|
|POST|/api/auth/whatsapp/cancel|public|yes|400|3.43|0|0|PASS|NOT TESTED|
|GET|/webhooks/whatsapp|public|no|403|2.24|0|0|PASS|NOT TESTED|
|POST|/webhooks/whatsapp|public|yes|503|7.76|0|0|PASS|NOT TESTED|
|GET|/health/live|public|no|200|2.41|0|0|PASS|PASS|
|GET|/health/ready|public|no|503|15.51|0|0|PASS|PASS|
