import type { RequestHandler } from "express";
import { authMiddleware, deletionAuthMiddleware, provisioningAuthMiddleware } from "./auth.middleware.js";

// Explicit method/template inventory. Object, membership, role and lifecycle
// decisions remain with the existing transaction-aware resource services.
export const operations = {
  "entry": [
    "POST /api/auth/whatsapp",
    "POST /api/auth/whatsapp/status",
    "POST /api/auth/whatsapp/cancel",
    "POST /api/auth/login",
    "POST /api/auth/signup",
    "POST /api/auth/recovery/start",
    "POST /api/auth/recovery/verify",
    "POST /api/auth/recovery/reset"
  ],
  "credential": [
    "POST /api/auth/change-password",
    "POST /api/auth/verify-password"
  ],
  "self": [
    "POST /api/places/compact/history",
    "POST /api/places/contributions",
    "GET /api/places/contributions",
    "GET /api/users/me/departure-reminder-preferences",
    "PATCH /api/users/me/departure-reminder-preferences",
    "POST /api/users/cuser/fcm-token",
    "DELETE /api/users/cuser/fcm-token",
    "DELETE /api/users/cuser/fcm-token/:token",
    "GET /api/users/cuser/locations",
    "POST /api/users/cuser/locations",
    "PUT /api/users/cuser/locations/default",
    "GET /api/users/cuser/locations/:locationId",
    "PATCH /api/users/cuser/locations/:locationId",
    "DELETE /api/users/cuser/locations/:locationId",
    "GET /api/users/me/saved-locations",
    "POST /api/users/me/saved-locations",
    "GET /api/users/me/saved-locations/:id",
    "PATCH /api/users/me/saved-locations/:id",
    "DELETE /api/users/me/saved-locations/:id",
    "GET /api/users/me/default-starting-location",
    "PUT /api/users/me/default-starting-location",
    "DELETE /api/users/me/default-starting-location",
    "GET /api/users/cuser/location-preferences",
    "PATCH /api/users/cuser/location-preferences",
    "PUT /api/users/cuser/location-preferences/privacy",
    "PUT /api/users/cuser/location-preferences/transportation",
    "PUT /api/users/cuser/location-preferences/private-routing",
    "GET /api/users/cuser/location-preferences/private-routing/excluded-groups",
    "PUT /api/users/cuser/location-preferences/private-routing/excluded-groups/:groupId",
    "DELETE /api/users/cuser/location-preferences/private-routing/excluded-groups/:groupId",
    "GET /api/users/cuser/group-location-privacy",
    "GET /api/users/me/location-privacy",
    "PATCH /api/users/me/location-privacy",
    "PUT /api/users/me/location-consent",
    "DELETE /api/users/me/location-consent",
    "GET /api/users/me/location-consent/excluded-groups",
    "PUT /api/users/me/location-consent/excluded-groups/:groupId",
    "DELETE /api/users/me/location-consent/excluded-groups/:groupId",
    "GET /api/users/me/transportation-preferences",
    "PATCH /api/users/me/transportation-preferences",
    "PATCH /api/users/cuser",
    "POST /api/groups/invitees/lookup",
    "GET /api/outings/drafts",
    "POST /api/outings/drafts",
    "PATCH /api/outings/drafts/:id",
    "DELETE /api/outings/drafts/:id",
    "GET /api/outings/saved",
    "POST /api/outings/:id/save",
    "DELETE /api/outings/:id/save",
    "GET /api/places/saved",
    "POST /api/places/:id/save",
    "PATCH /api/places/:id/save",
    "DELETE /api/places/:id/save",
    "POST /api/places/geocoding",
    "GET /api/places/review-blocks",
    "DELETE /api/places/review-blocks/:id",
    "POST /api/places/:placeId/reviews/:reviewId/report",
    "PUT /api/places/:placeId/reviews/:reviewId/block"
  ],
  "personal": [
    "GET /api/outings/:outingId/my-departure-reminder",
    "PUT /api/outings/:outingId/my-departure-reminder",
    "DELETE /api/outings/:outingId/my-departure-reminder",
    "GET /api/smart-meetups/:sessionId/recommendations/:placeId/my-route",
    "GET /api/outings/:outingId/my-route",
    "GET /api/smart-meetups/:sessionId/recommendations/:placeId/transportation",
    "GET /api/smart-meetups/:sessionId/my-starting-location",
    "PUT /api/smart-meetups/:sessionId/my-starting-location",
    "DELETE /api/smart-meetups/:sessionId/my-starting-location",
    "GET /api/outings/:outingId/my-starting-location",
    "PUT /api/outings/:outingId/my-starting-location",
    "DELETE /api/outings/:outingId/my-starting-location",
    "GET /api/places/:placeId/my-rating",
    "PUT /api/places/:placeId/my-rating",
    "PATCH /api/places/:placeId/my-rating",
    "DELETE /api/places/:placeId/my-rating"
  ],
  "bootstrap": [
    "POST /api/users/sync",
    "GET /api/users/cuser"
  ],
  "erasure": [
    "DELETE /api/users/cuser",
    "DELETE /api/users/:id"
  ],
  "directory": [
    "GET /api/users",
    "GET /api/users/:id"
  ],
  "catalog": [
    "GET /api/routing/capabilities",
    "GET /api/place-brands/:id/branches",
    "GET /api/place-brands/:id",
    "POST /api/places/compact",
    "GET /api/places/geojson",
    "GET /api/places/recommendations",
    "GET /api/places/licenses",
    "GET /api/places/categories",
    "GET /api/places/vibes",
    "GET /api/places/geography",
    "GET /api/places/version",
    "GET /api/places/changes",
    "GET /api/places/:placeId/ratings",
    "GET /api/places/:placeId/reviews",
    "GET /api/places/nearby",
    "GET /api/places",
    "GET /api/places/:id",
    "GET /api/places/:id/hours",
    "GET /api/places/:id/images",
    "GET /api/places/:id/prices"
  ],
  "meetup": [
    "POST /api/smart-meetups/:sessionId/location-requests",
    "POST /api/groups/:groupId/smart-meetup",
    "GET /api/smart-meetups/filter-options",
    "GET /api/smart-meetups/:sessionId/results",
    "POST /api/smart-meetups/:sessionId/searches",
    "GET /api/smart-meetups/:sessionId/searches/current",
    "POST /api/smart-meetups/:sessionId/searches/restart",
    "GET /api/smart-meetups/:sessionId/searches/:searchId",
    "GET /api/smart-meetups/:sessionId/searches/:searchId/results",
    "POST /api/smart-meetups/:sessionId/searches/:searchId/more",
    "POST /api/smart-meetups/:sessionId/searches/:searchId/cancel",
    "POST /api/smart-meetups/:sessionId/calculate",
    "GET /api/smart-meetups/:sessionId/calculations/:calculationId",
    "GET /api/smart-meetups/:sessionId",
    "GET /api/smart-meetups/:sessionId/readiness",
    "POST /api/smart-meetups/:sessionId/refresh",
    "GET /api/smart-meetups/:sessionId/preferences",
    "PUT /api/smart-meetups/:sessionId/preferences",
    "POST /api/smart-meetups/:sessionId/preferences/reset",
    "PATCH /api/smart-meetups/:sessionId/preferences",
    "DELETE /api/smart-meetups/:sessionId"
  ],
  "selfGroup": [
    "GET /api/groups/:groupId/cuser/location-privacy",
    "PUT /api/groups/:groupId/cuser/location-privacy",
    "DELETE /api/groups/:groupId/cuser/location-privacy"
  ],
  "group": [
    "GET /api/groups/cuser",
    "GET /api/groups",
    "GET /api/groups/:id",
    "GET /api/groups/:id/members"
  ],
  "create": [
    "POST /api/groups",
    "POST /api/outings"
  ],
  "groupAdmin": [
    "PATCH /api/groups/:id",
    "DELETE /api/groups/:id",
    "DELETE /api/groups/:id/pending-memberships/:invitationId",
    "POST /api/groups/:id/invitations",
    "POST /api/groups/:id/members"
  ],
  "district": [
    "GET /api/groups/:groupId/members/:userId/starting-location-area"
  ],
  "membership": [
    "DELETE /api/groups/:id/members/:userId"
  ],
  "invitee": [
    "GET /api/invitations",
    "POST /api/invitations/:invitationId/accept",
    "POST /api/invitations/:invitationId/decline",
    "POST /api/outings/:id/invitations/accept",
    "POST /api/outings/:id/invitations/decline"
  ],
  "participant": [
    "GET /api/outings/cuser",
    "GET /api/outings",
    "GET /api/outings/:id",
    "GET /api/outings/:id/attendance",
    "GET /api/outings/:id/guests",
    "GET /api/outings/:id/arrivals",
    "GET /api/outings/:id/vote-options",
    "GET /api/outings/:id/voting-state"
  ],
  "organizer": [
    "POST /api/outings/:id/cancel",
    "PATCH /api/outings/:id",
    "DELETE /api/outings/:id",
    "POST /api/outings/:id/guests",
    "DELETE /api/outings/:id/guests/:userId",
    "POST /api/outings/:id/vote-options",
    "PUT /api/outings/:id/vote-options",
    "DELETE /api/outings/:id/vote-options/:optionId",
    "POST /api/outings/:id/tie-break",
    "PUT /api/outings/:id/confirmed-venue",
    "POST /api/outings/:id/voting/revote"
  ],
  "participation": [
    "PATCH /api/outings/:id/activity-view",
    "PUT /api/outings/:id/attendance",
    "PUT /api/outings/:id/arrivals/self"
  ],
  "ballot": [
    "GET /api/outings/:id/votes",
    "PUT /api/outings/:id/votes",
    "POST /api/outings/:id/votes",
    "DELETE /api/outings/:id/votes",
    "DELETE /api/outings/:id/votes/:optionId"
  ],
  "chat": [
    "GET /api/outings/:outingId/messages",
    "POST /api/outings/:outingId/messages",
    "PATCH /api/outings/:outingId/read",
    "PATCH /api/outings/:outingId/messages/:messageId",
    "DELETE /api/outings/:outingId/messages/:messageId"
  ],
  "curator": [
    "GET /api/places/contributions/queue",
    "PATCH /api/places/contributions/:id/decision",
    "GET /api/places/sync/status",
    "GET /api/places/sync/history",
    "POST /api/places/sync",
    "GET /api/places/review-reports",
    "PATCH /api/places/review-reports/:id/dismiss",
    "PATCH /api/places/:placeId/reviews/:reviewId/moderation",
    "POST /api/places",
    "PATCH /api/places/:id",
    "DELETE /api/places/:id",
    "PUT /api/places/:id/hours",
    "DELETE /api/places/:id/hours/:hourId",
    "POST /api/places/:id/images",
    "DELETE /api/places/:id/images/:imageId",
    "POST /api/places/:id/prices",
    "DELETE /api/places/:id/prices/:priceId"
  ],
  "inbox": [
    "GET /api/notifications",
    "GET /api/notifications/sync",
    "PATCH /api/notifications/read",
    "GET /api/notifications/preferences",
    "PATCH /api/notifications/preferences",
    "GET /api/notifications/:id/system-payload",
    "PATCH /api/notifications/:id/read"
  ],
  "mock": [
    "PUT /api/media/mock-upload/:key",
    "GET /api/media/mock-download/:key"
  ],
  "assetRead": [
    "POST /api/media/signed-urls",
    "GET /api/media/:id/url"
  ],
  "assetWrite": [
    "POST /api/media/upload-url",
    "POST /api/media/:id/confirm",
    "DELETE /api/media/:id"
  ]
} as const;

const policies = new Map<string, keyof typeof operations>();
for (const policy of Object.keys(operations) as (keyof typeof operations)[]) {
  for (const operation of operations[policy]) {
    if (policies.has(operation)) throw new Error("Duplicate route policy");
    policies.set(operation, policy);
  }
}

type Route = { method: string; path: string; pattern: RegExp };
export function sessionGate(inventory: () => Route[]): RequestHandler {
  return (req, res, next) => {
    const method = req.method === "HEAD" ? "GET" : req.method;
    const path = "/api" + req.path.toLowerCase();
    const route = inventory().find(r => r.method === method && r.pattern.test(path));
    const policy = route && policies.get(method + " " + route.path);
    if (!policy || (policy === "mock" && process.env.NODE_ENV === "production")) {
      res.status(404).json({ success: false, message: "Route not found" });
      return;
    }
    switch (policy) {
      case "entry":
      case "catalog":
      case "mock":
      case "assetRead": // Public assets only unless the media service authorizes the caller.
        return next();
      case "bootstrap": return provisioningAuthMiddleware(req, res, next);
      case "erasure": return deletionAuthMiddleware(req, res, next);
      default: return authMiddleware(req, res, next);
    }
  };
}
