import { extendSavedLocationsOpenApi } from "./saved-locations-openapi.js";
import { extendLocationPrivacyOpenApi } from "./location-privacy-openapi.js";
import { extendSettings } from "./settings-openapi.js";
import { extendRoutePreviewOpenApi } from "./route-preview-openapi.js";
import { extendMeetupOpenApi } from "./meetup-openapi.js";
import { extendLocationTravelNotificationOpenApi } from "./location-travel-notification-openapi.js";
import { extendPlaceReviewsOpenApi } from "./place-reviews-openapi.js";
import { extendContributionsOpenApi } from "./place-contributions-openapi.js";
import { extendPlacesOpenApi } from "./places-openapi.js";
import { notificationEventTypes } from "../types/notifications/notification-event.types.js";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import swaggerJsdoc from "swagger-jsdoc";

const projectRoot = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "../..",
);

function toPosix(value: string): string {
  return value.replaceAll("\\", "/");
}

/**
 * Prefer source files so JSDoc stays the source of truth in development.
 * Fall back to compiled output when only `dist` is present.
 */
function annotationGlobs(): string[] {
  const hasSource = fs.existsSync(path.join(projectRoot, "src", "routes"));
  const root = hasSource ? "src" : "dist";
  const ext = hasSource ? "ts" : "js";

  return [
    toPosix(path.join(projectRoot, root, `app.${ext}`)),
    toPosix(path.join(projectRoot, root, "routes", "**", `*.${ext}`)),
  ];
}

type JsonSchema = Record<string, unknown>;

function ref(name: string): JsonSchema {
  return { $ref: `#/components/schemas/${name}` };
}

function envelope(data: JsonSchema): JsonSchema {
  return {
    allOf: [
      ref("SuccessEnvelope"),
      {
        type: "object",
        required: ["data"],
        properties: { data },
      },
    ],
  };
}

function itemResponse(schemaName: string): JsonSchema {
  return envelope(ref(schemaName));
}

function listResponse(schemaName: string): JsonSchema {
  return envelope({
    type: "array",
    items: ref(schemaName),
  });
}

function errorResponse(description: string, example: string) {
  return {
    description,
    content: {
      "application/json": {
        schema: ref("ErrorResponse"),
        example: { success: false, message: example },
      },
    },
  };
}

const uuid = { type: "string", format: "uuid" };
const dateTime = { type: "string", format: "date-time" };
const firebaseUid = {
  type: "string",
  maxLength: 128,
  description: "Firebase Authentication UID",
};
const phone = {
  type: "string",
  minLength: 10,
  maxLength: 13,
  pattern: "^\\+?[0-9]+$",
  example: "+201234567890",
};
const vibeEnum = ["food", "activity", "outdoor", "movie"];
const priceLevelEnum = ["free", "budget", "moderate", "expensive", "luxury"];
const weekdayEnum = [
  "monday",
  "tuesday",
  "wednesday",
  "thursday",
  "friday",
  "saturday",
  "sunday",
];
const outingStatusEnum = ["draft", "voting", "confirmed", "cancelled", "past"];
const invitationStatusEnum = [
  "pending",
  "accepted",
  "declined",
  "expired",
  "revoked",
];
const occasionEnum = ["none", "birthday", "wedding", "celebration", "other"];
const outingTypeEnum = ["group", "special_event"];
const attendanceEnum = ["going", "not_going", "maybe"];
const roleEnum = ["owner", "member"];

const swaggerOptions: swaggerJsdoc.OAS3Options = {
  definition: {
    openapi: "3.0.0",
    info: {
      title: "Yalla 5roga API",
      version: "1.0.0",
      description: [
        "API documentation for the Yalla 5roga backend.",
        "",
        "Sections (in order): System, Authentication, Users, Groups, Group Invitations, Invitations, Outings, Saved Outings, Places, Notifications, Chat, Media.",
        "Every client uses the same `/api` paths and the same response shape.",
        "",
        "Protected operations require a Firebase Authentication ID token (JWT), not an FCM device token.",
        "The auth middleware reads `Authorization: Bearer <token>` and verifies it with Firebase Admin `verifyIdToken`.",
        "In Swagger UI: click Authorize, paste the ID token only, then Execute. Swagger adds the `Bearer` prefix — do not paste `Bearer ` yourself.",
        "Neon PostgreSQL is the only application data store (profiles, passwords, groups, outings, etc.).",
        "Phone/password credentials are stored in Neon (`users.password_hash`). Canonical clients call `POST /api/auth/signup` and `POST /api/auth/login`, which return `idToken` + `customToken`.",
        "Firebase Auth is identity-only: a UID, phone binding and custom sessions. Signup verifies phoneVerificationToken and provisions a Firebase UID. Application profiles and passwords stay in Neon.",
        "POST /api/users/sync links verified-phone pending invitations without accepting them. A change challenge preserves the current UID.",
        "Mobile clients can also use Flutter `currentUser.getIdToken(true)`. ID tokens expire after one hour.",
        "Authorize with the ID token returned by signup or login. Sync a new phone identity before accessing account resources.",
        "`GET /api/users/cuser` returns 404 until a Neon profile row exists.",
        "",
        "Successful responses use `{ success: true, data }`.",
        "Handled errors use `{ success: false, message }`.",
      ].join("\n"),
    },
    servers: [
      {
        url: "/",
        description: "This server",
      },
    ],
    tags: [
      { name: "WhatsApp", description: "Operator delivery diagnostics" },
      {
        name: "System",
        description: "Process health and database health checks",
      },
      {
        name: "Authentication",
        description:
          "Phone/password against Neon with reverse WhatsApp proof at signup",
      },
      {
        name: "Users",
        description:
          "Authenticated user operations, Firebase sync, FCM device tokens, and user listing/management",
      },
      {
        name: "Groups",
        description: "My groups and group CRUD",
      },
      {
        name: "Group Members",
        description: "Group membership list, add, and remove",
      },
      {
        name: "Group Invitations",
        description: "Add by phone and revoke pending phone memberships",
      },
      {
        name: "Invitations",
        description:
          "Invitee inbox: list pending group invitations, accept, and decline",
      },
      {
        name: "Outings",
        description: "My outings, outing CRUD, and cancel",
      },
      {
        name: "Outing Drafts",
        description: "Create, list, update, and delete outing drafts",
      },
      {
        name: "Saved Outings",
        description: "List, save, and unsave outings for the authenticated user",
      },
      {
        name: "Outing Participants",
        description: "Attendance, guests, and outing invitation accept/decline",
      },
      {
        name: "Outing Voting",
        description: "Vote options, votes, voting state, and tie-break",
      },
      {
        name: "Outing Chat",
        description: "Outing messages and mark-read under /api/outings/{outingId}",
      },
      {
        name: "Places",
        description:
          "Nearby places, place CRUD, saved places, opening hours, images, and prices",
      },
      {
        name: "Place Reviews",
        description: "Branch ratings, written reviews, reports and moderation",
      },
      {
        name: "Smart Meetup",
        description: "Meetup sessions, private inputs, discovery and results",
      },
      {
        name: "Routing",
        description: "Routing capabilities and authorized route previews",
      },
      {
        name: "Notifications",
        description: "List notifications and mark them as read",
      },
      {
        name: "Settings",
        description: "Authenticated user support feedback and settings",
      },
      {
        name: "Media",
        description:
          "Direct-to-R2 media uploads, access-checked delivery URLs, and owner deletes. Private media (profiles, groups, outings, chat) is only served through short-lived signed URLs; public place media uses the Cloudflare CDN.",
      },
    ],
    security: [{ bearerAuth: [] }],
    components: {
      securitySchemes: {
        monitoringToken: { type: "http", scheme: "bearer", description:"Private monitoring credential" },
        bearerAuth: {
          type: "http",
          scheme: "bearer",
          bearerFormat: "JWT",
          description:
            "Firebase Authentication ID token from `getIdToken()`. Paste the JWT only. Swagger sends `Authorization: Bearer <token>`. Do not paste an FCM token or a second Bearer prefix.",
        },
      },
      parameters: {
        UserId: {
          name: "id",
          in: "path",
          required: true,
          description: "Firebase UID of the user",
          schema: firebaseUid,
        },
        UuidId: {
          name: "id",
          in: "path",
          required: true,
          description: "Resource UUID",
          schema: uuid,
        },
        MemberUserId: {
          name: "userId",
          in: "path",
          required: true,
          description: "Firebase UID of the member or guest",
          schema: firebaseUid,
        },
        ChatOutingId: {
          name: "outingId",
          in: "path",
          required: true,
          description: "Outing UUID",
          schema: uuid,
        },
        InvitationId: {
          name: "invitationId",
          in: "path",
          required: true,
          description: "Group invitation UUID",
          schema: uuid,
        },
        HourId: {
          name: "hourId",
          in: "path",
          required: true,
          schema: uuid,
        },
        ImageId: {
          name: "imageId",
          in: "path",
          required: true,
          schema: uuid,
        },
        PriceId: {
          name: "priceId",
          in: "path",
          required: true,
          schema: uuid,
        },
        OptionId: {
          name: "optionId",
          in: "path",
          required: true,
          description: "Vote option UUID",
          schema: uuid,
        },
      },
      responses: {
        Conflict: errorResponse("Resource changed or conflicts with existing state", "Draft changed; reload before saving",
        ),
        TooManyRequests: errorResponse("HTTP API request limit exceeded; honor Retry-After", "Too many requests. Try again later.",
        ),
        BadRequest: errorResponse(
          "The request body, query, or path failed validation",
          "name: name is required",
        ),
        Unauthorized: errorResponse(
          "Missing, invalid, or expired Firebase ID token",
          "Missing Bearer token",
        ),
        Forbidden: errorResponse(
          "The authenticated user is not allowed to perform this action",
          "Forbidden",
        ),
        NotFound: errorResponse(
          "The requested resource does not exist",
          "Resource not found",
        ),
        InternalServerError: errorResponse(
          "Unexpected server error",
          "Internal server error",
        ),
      },
      requestBodies: {
        DeleteAccount: {
          description: "Include exactly one reauthentication credential for an initial request.",
          content: { "application/json": { schema: {
            oneOf: [
              { type: "object", additionalProperties: false, required: ["currentPassword"],
                properties: { currentPassword: { type: "string", format: "password", minLength: 6, maxLength: 128 } } },
              { type: "object", additionalProperties: false, required: ["phoneVerificationToken"],
                properties: { phoneVerificationToken: { type: "string", maxLength: 10000 } } },
            ],
          } } },
        },
        MediaUploadRequest: {
          required: true,
          content: {
            "application/json": { schema: ref("MediaUploadRequest") },
          },
        },
        MediaSignedUrlsRequest: {
          required: true,
          content: {
            "application/json": { schema: ref("MediaSignedUrlsRequest") },
          },
        },
        Login: {
          required: true,
          content: {
            "application/json": { schema: ref("LoginRequest") },
          },
        },
        Signup: {
          required: true,
          content: {
            "application/json": { schema: ref("SignupRequest") },
          },
        },
        SyncUser: {
          required: false,
          description:
            "Optional bootstrap fields for the first sync only. Identity comes from the Bearer token. Do not send a password. Existing profile fields are never overwritten by this body.",
          content: {
            "application/json": { schema: ref("SyncUserRequest") },
          },
        },
        UpdateUser: {
          required: true,
          content: {
            "application/json": { schema: ref("UpdateUserRequest") },
          },
        },
        CreateGroup: {
          required: true,
          content: {
            "application/json": { schema: ref("CreateGroupRequest") },
          },
        },
        UpdateGroup: {
          required: true,
          content: {
            "application/json": { schema: ref("UpdateGroupRequest") },
          },
        },
        AddGroupMember: {
          required: true,
          content: {
            "application/json": { schema: ref("AddGroupMemberRequest") },
          },
        },
        InviteToGroup: {
          required: true,
          description:
            "Phone number to invite. International numbers and Egyptian numbers without a country code are accepted.",
          content: {
            "application/json": { schema: ref("InviteToGroupRequest") },
          },
        },
        SendMessage: {
          required: true,
          content: {
            "application/json": { schema: ref("SendMessageRequest") },
          },
        },
        CreateOuting: {
          required: true,
          content: {
            "application/json": { schema: ref("CreateOutingRequest") },
          },
        },
        UpdateOuting: {
          required: true,
          content: {
            "application/json": { schema: ref("UpdateOutingRequest") },
          },
        },
        Attendance: {
          required: true,
          content: {
            "application/json": { schema: ref("AttendanceRequest") },
          },
        },
        AddGuest: {
          required: true,
          content: {
            "application/json": { schema: ref("AddGuestRequest") },
          },
        },
        CreateVoteOption: {
          required: true,
          content: {
            "application/json": { schema: ref("CreateVoteOptionRequest") },
          },
        },
        CastVote: {
          required: true,
          content: {
            "application/json": { schema: ref("CastVoteRequest") },
          },
        },
        OutingDraft: {
          required: true,
          content: {
            "application/json": { schema: ref("OutingDraftRequest") },
          },
        },
        CreatePlace: {
          required: true,
          content: {
            "application/json": { schema: ref("CreatePlaceRequest") },
          },
        },
        UpdatePlace: {
          required: true,
          content: {
            "application/json": { schema: ref("UpdatePlaceRequest") },
          },
        },
        UpsertPlaceHour: {
          required: true,
          content: {
            "application/json": { schema: ref("UpsertPlaceHourRequest") },
          },
        },
        CreatePlaceImage: {
          required: true,
          content: {
            "application/json": { schema: ref("CreatePlaceImageRequest") },
          },
        },
        CreatePlacePrice: {
          required: true,
          content: {
            "application/json": { schema: ref("CreatePlacePriceRequest") },
          },
        },
      },
      schemas: {
        SuccessEnvelope: {
          type: "object",
          required: ["success"],
          properties: {
            success: { type: "boolean", example: true },
          },
        },
        ErrorResponse: {
          type: "object",
          required: ["success", "message"],
          properties: {
            success: { type: "boolean", example: false },
            message: { type: "string" },
            code: { type: "string", description: "Stable error code when available." },
          },
        },
        HealthOk: {
          type: "object",
          required: ["success", "message", "database"],
          properties: {
            success: { type: "boolean", example: true },
            message: { type: "string", example: "OK" },
            database: { type: "string", example: "connected" },
          },
        },
        HealthError: {
          type: "object",
          required: ["success", "message", "database"],
          properties: {
            success: { type: "boolean", example: false },
            message: {
              type: "string",
              example: "Database connection failed",
            },
            database: { type: "string", example: "disconnected" },
            error: { type: "string" },
          },
        },
        LoginRequest: {
          type: "object", additionalProperties: false,
          required: ["phone", "password"],
          properties: {
            phone: phone,
            password: { type: "string", minLength: 6, maxLength: 128 },
          },
        },
        SignupRequest: {
          type: "object", additionalProperties: false,
          required: ["name", "password", "phoneVerificationToken"],
          anyOf: [{ required: ["phone"] }, { required: ["phoneNumber"] }],
          properties: {
            name: { type: "string", minLength: 1, maxLength: 30 },
            password: { type: "string", minLength: 6, maxLength: 128, description: "New passwords are limited to 72 UTF-8 bytes.",
            },
            phoneNumber: {
              type: "string", minLength: 8, maxLength: 20, pattern: "^\\+?[0-9\\s().-]+$",
              description: "Accepted alias of phone",
            },
            phone: { type: "string", minLength: 8, maxLength: 20, pattern: "^\\+?[0-9\\s().-]+$",
            },
            phoneVerificationToken: {
              type: "string", minLength: 1, maxLength: 10000,
              description: "Verified WhatsApp signup challenge as id.credential.",
            },
          },
          description:
            "Provide phone or phoneNumber plus phoneVerificationToken. Signup creates the identity and links pending invitation identities without accepting them.",
        },
        AuthSession: {
          type: "object",
          required: ["idToken", "refreshToken", "expiresIn", "uid", "customToken",
          ],
          properties: {
            idToken: {
              type: "string",
              description: "Firebase Authentication ID token (JWT)",
            },
            refreshToken: { type: "string" },
            expiresIn: {
              type: "string",
              description: "ID token lifetime in seconds",
              example: "3600",
            },
            uid: firebaseUid,
            customToken: {
              type: "string",
              description:
                "Firebase custom token. Mobile clients call signInWithCustomToken so Auth can refresh ID tokens.",
            },
            user: {
              allOf: [ref("User")],
              nullable: true,
              description:
                "Neon profile without credential fields. Present after phone/password signup or login when a password_hash row exists.",
            },
          },
        },
        AuthSessionResponse: itemResponse("AuthSession"),
        SyncUserRequest: {
          type: "object",
          properties: {
            phoneVerificationToken: {
              type: "string", minLength: 1, maxLength: 10000,
              description: "Optional verified WhatsApp change challenge as id.credential. Caller remains the Bearer UID. Registered identities are never merged.",
            },
            name: {
              type: "string",
              minLength: 1,
              maxLength: 200,
              description:
                "Optional create-time bootstrap only. Ignored when a profile already exists.",
            },
            phoneNumber: {
              ...phone,
              description:
                "Alias of phone. Unverified. Ignored when a profile phone already exists.",
            },
            phone: {
              ...phone,
              description:
                "Accepted alias of phoneNumber. Unverified. Never treated as Firebase-verified.",
            },
            image_url: {
              type: "string",
              format: "uri",
              maxLength: 2048,
              nullable: true,
              description:
                "Optional create-time bootstrap only. Ignored when a profile already exists.",
            },
          },
          description:
            "Use the application session from signup or login. Body fields cannot overwrite an existing profile.",
        },
        InvitationSyncState: {
          type: "object",
          required: ["phoneVerified", "status", "claimedGroupIds"],
          properties: {
            phoneVerified: { type: "boolean" },
            status: {
              type: "string",
              enum: ["claimed", "none", "phone_verification_required"],
              description:
                "claimed means pending rows were linked to this verified account, not accepted. phone_verification_required means no verified phone is available.",
            },
            claimedGroupIds: {
              type: "array",
              items: uuid,
            },
          },
        },
        SyncUserResponse: {
          allOf: [
            ref("SuccessEnvelope"),
            {
              type: "object",
              required: ["data", "invitations"],
              properties: {
                data: ref("User"),
                invitations: ref("InvitationSyncState"),
              },
            },
          ],
        },
        UpdateUserRequest: {
          type: "object", additionalProperties: false,
          properties: {
            name: { type: "string", minLength: 1, maxLength: 30 },
            image_url: {
              type: "string",
              format: "uri",
              maxLength: 2048,
              nullable: true,
            },
          },
        },
        User: {
          type: "object",
          required: ["id", "name", "has_password", "created_at", "updated_at"],
          properties: {
            id: firebaseUid,
            name: { type: "string", maxLength: 30 },
            phone: {
              type: "string",
              maxLength: 16,
              description: "Unique E.164 lookup number.",
            },
            has_password: { type: "boolean" },
            location_onboarding_completed: {
              type: "boolean",
              description: "Whether the account currently has at least one valid saved location. Derived from saved locations; owner only.",
            },
            image_url: { type: "string", nullable: true },
            created_at: dateTime,
            updated_at: dateTime,
          },
        },
        UserResponse: itemResponse("User"),
        UserListResponse: listResponse("User"),
        UserSummary: {
          type: "object",
          required: ["id", "name", "created_at", "updated_at"],
          properties: {
            id: firebaseUid,
            name: { type: "string", maxLength: 30 },
            image_url: { type: "string", nullable: true },
            created_at: dateTime,
            updated_at: dateTime,
          },
          description:
            "Directory-safe profile fields. Phone and credential state are never included.",
        },
        UserSummaryListResponse: listResponse("UserSummary"),
        UserSummaryResponse: itemResponse("UserSummary"),
        CreateGroupRequest: {
          type: "object",
          required: ["name"],
          properties: {
            name: { type: "string", minLength: 3, maxLength: 30 },
            bio: { type: "string", maxLength: 160 },
            image_url: {
              type: "string",
              format: "uri",
              maxLength: 2048,
              description: "Optional. Omit or send empty string to use the default cover.",
            },
          },
        },
        UpdateGroupRequest: {
          type: "object",
          properties: {
            name: { type: "string", minLength: 3, maxLength: 30 },
            bio: { type: "string", maxLength: 160 },
            image_url: { type: "string", format: "uri", maxLength: 2048 },
          },
        },
        AddGroupMemberRequest: {
          type: "object",
          required: ["phoneNumber"],
          properties: {
            phoneNumber: phone,
            role: { type: "string", enum: ["member"], default: "member" },
          },
        },
        Group: {
          type: "object",
          required: [
            "id",
            "name",
            "bio",
            "image_url",
            "created_by",
            "created_at",
            "updated_at",
          ],
          properties: {
            id: uuid,
            name: { type: "string", maxLength: 30 },
            bio: { type: "string", maxLength: 160 },
            image_url: { type: "string" },
            created_by: { ...firebaseUid, description: "Current V2 group owner under the existing API key." },
            created_at: dateTime,
            updated_at: dateTime,
            unread_messages_count: { type: "integer", minimum: 0 },
            unseen_outings_count: { type: "integer", minimum: 0 },
            unseen_voting_sessions_count: { type: "integer", minimum: 0 },
            activity_items: {
              type: "array",
              items: {
                type: "object",
                properties: {
                  outing_id: uuid,
                  outing_title: { type: "string" },
                  unread_messages_count: { type: "integer", minimum: 0 },
                  latest_unread_message_id: { ...uuid, nullable: true },
                  unseen_outing: { type: "boolean" },
                  outing_expires_at: { ...dateTime, nullable: true },
                  unseen_voting_round: { type: "integer", minimum: 1, nullable: true },
                  voting_expires_at: { ...dateTime, nullable: true },
                },
              },
            },
            member_count: {
              type: "integer",
              minimum: 0,
              description:
                "Accepted group_members count. Starts at 1 after create (creator/owner).",
            },
            avatars: {
              type: "array",
              maxItems: 2,
              items: { type: "string" },
              description:
                "Ready profile image references for active members in caller-scoped group responses.",
            },
            my_role: {
              type: "string",
              enum: roleEnum,
              description: "Caller's membership role when returned from scoped list/create.",
            },
          },
        },
        GroupResponse: itemResponse("Group"),
        GroupListResponse: listResponse("Group"),
        GroupMember: {
          type: "object",
          required: ["group_id", "user_id", "role", "joined_at"],
          properties: {
            group_id: uuid,
            user_id: firebaseUid,
            role: { type: "string", enum: roleEnum, description: "Derived from the group's owner and active membership." },
            joined_at: dateTime,
            name: { type: "string", description: "Profile display name" },
            phone: { type: "string", nullable: true },
            image_url: { type: "string", nullable: true },
          },
        },
        GroupMemberResponse: itemResponse("GroupMember"),
        GroupMemberListResponse: {
          allOf: [
            listResponse("GroupMember"),
            {
              type: "object",
              required: ["pending_members", "invitation_history"],
              properties: {
                app_download_url: { type: "string", nullable: true },
                invitation_history: {
                  type: "array",
                  description: "Group-scoped invitation history, newest first. Only active group members can read it. Unmasked phone numbers are visible only to the group owner or the inviter.",
                  items: {
                    type: "object",
                    required: ["invitation_id", "invited_phone", "invitee_name", "inviter_name", "status", "created_at",
                    ],
                    properties: {
                      invitation_id: uuid,
                      invited_phone: { type: "string", nullable: true },
                      phone_masked: { type: "string", nullable: true },
                      invitee_name: { type: "string", nullable: true },
                      inviter_name: { type: "string" },
                      status: { type: "string", enum: ["pending", "accepted", "declined", "expired", "revoked",
                        ],
                      },
                      created_at: dateTime,
                      expires_at: dateTime,
                      accepted_at: { type: "string", format: "date-time", nullable: true },
                      declined_at: { type: "string", format: "date-time", nullable: true },
                      revoked_at: { type: "string", format: "date-time", nullable: true },
                    },
                  },
                },
                pending_members: {
                  type: "array",
                  items: {
                    type: "object",
                    required: ["invitation_id", "phone", "status"],
                    properties: {
                      invitation_id: uuid,
                      phone: { type: "string", nullable: true, example: "+201001234567" },
                      phone_masked: { type: "string", nullable: true },
                      is_registered: { type: "boolean" },
                      invitee_name: { type: "string", nullable: true },
                      invited_by_user_id: { type: "string" },
                      expires_at: dateTime,
                      created_at: dateTime,
                      status: { type: "string", enum: ["pending"] },
                    },
                  },
                },
              },
            },
          ],
        },
        InviteToGroupRequest: {
          type: "object",
          required: ["phoneNumber"],
          properties: {
            whatsappOptIn: { type: "boolean", description: "Deprecated. Ignored. Only a signed inbound opt-in can authorize automated delivery.",
            },
            phoneNumber: {
              type: "string",
              minLength: 8,
              maxLength: 20,
              example: "+201001234567",
            },
          },
        },
        GroupInvitationResult: {
          type: "object",
          required: ["outcome", "invitation_id", "whatsapp_url"],
          properties: {
            outcome: {
              type: "string",
              enum: ["member_added", "invited"],
            },
            invitation_id: { ...uuid, nullable: true },
            notification_queued: { type: "boolean", description: "True when delivery is queued. This does not confirm delivery." },
            whatsapp_url: {
              type: "string",
              format: "uri",
              nullable: true,
              description:
                "Legacy field. Group invitations no longer require a click-to-chat URL.",
            },
            status: {
              type: "string",
              enum: invitationStatusEnum,
            },
            invited_phone: {
              type: "string",
              description: "Normalized E.164 phone number",
              example: "+201001234567",
            },
            member: ref("GroupMember"),
          },
        },
        GroupInvitationResponse: itemResponse("GroupInvitationResult"),
        GroupInvitationRecord: {
          type: "object",
          properties: {
            id: uuid,
            group_id: uuid,
            invited_by_user_id: firebaseUid,
            invited_phone: { type: "string", example: "+201001234567" },
            user_id: { ...firebaseUid, nullable: true },
            status: { type: "string", enum: invitationStatusEnum },
            expires_at: dateTime,
            created_at: dateTime,
            updated_at: dateTime,
          },
        },
        GroupInvitationRecordResponse: itemResponse("GroupInvitationRecord"),
        GroupInvitationConflict: {
          allOf: [
            ref("ErrorResponse"),
            {
              type: "object",
              properties: {
                data: {
                  type: "object",
                  properties: {
                    outcome: {
                      type: "string",
                      enum: ["already_pending", "already_member"],
                    },
                    invitation_id: { ...uuid, nullable: true },
                    whatsapp_url: { type: "string", format: "uri", nullable: true,
                    },
                    status: { type: "string", enum: ["pending"] },
                    member: ref("GroupMember"),
                  },
                },
              },
            },
          ],
        },
        UserInvitation: {
          type: "object",
          required: [
            "invitation_id",
            "group_id",
            "group_name",
            "group_image",
            "invited_phone",
            "status",
            "created_at",
            "inviter_name",
          ],
          properties: {
            invitation_id: uuid,
            group_id: uuid,
            group_name: { type: "string" },
            group_image: { type: "string" },
            invited_phone: {
              type: "string",
              example: "+201001234567",
              description: "Normalized E.164 phone on the invitation record",
            },
            status: { type: "string", enum: invitationStatusEnum },
            created_at: dateTime,
            inviter_name: { type: "string" },
          },
        },
        UserInvitationListResponse: listResponse("UserInvitation"),
        InvitationDecisionResult: {
          type: "object",
          required: ["invitation_id", "group_id", "status"],
          properties: {
            invitation_id: uuid,
            group_id: uuid,
            status: {
              type: "string",
              enum: invitationStatusEnum,
              description:
                "Persisted status after the request. A repeated accept or decline returns the stored status instead of rewriting it.",
            },
          },
        },
        AcceptInvitationResponse: itemResponse("InvitationDecisionResult"),
        DeclineInvitationResponse: itemResponse("InvitationDecisionResult"),
        SendMessageRequest: {
          type: "object",
          properties: {
            messageType: { type: "string", enum: ["text", "voice"], default: "text" },
            text: { type: "string", maxLength: 2000, description: "Plain text or stable mention tokens <@URI-encoded-user-id|URI-encoded-name>. Required for text messages; optional caption for voice messages. Mention IDs must be current chat participants. Names are canonicalized from Neon; malformed encodings and overlength canonical text return 400. Legacy @name remains plain text.",
            },
            audioMediaId: { ...uuid, description: "Confirmed chat audio media asset ID (required when messageType is voice)." },
            audioDurationMs: { type: "integer", minimum: 500, maximum: 300000, description: "Recorded voice note duration in milliseconds (required when messageType is voice)." },
            audioWaveform: { type: "array", maxItems: 64, items: { type: "integer", minimum: 0, maximum: 100 }, description: "Normalized waveform bars (0..100) for rendering." },
            replyToMessageId: { ...uuid, nullable: true, description: "Optional message ID in the same outing being replied to." },
            clientMessageId: {
              ...uuid,
              description:
                "Optional client-generated idempotency key. Resending with the same value returns the stored message instead of creating a duplicate.",
            },
          },
        },
        ChatReplyPreview: {
          type: "object",
          required: ["id", "sender_id", "sender", "message_type", "text", "is_deleted"],
          properties: {
            id: uuid,
            sender_id: firebaseUid,
            sender: { type: "string" },
            message_type: { type: "string", enum: ["text", "voice"] },
            text: { type: "string", maxLength: 2000 },
            audio_duration_ms: { type: "integer", nullable: true },
            is_deleted: { type: "boolean" },
          },
        },
        ChatReceiptAckRequest: {
          type: "object",
          required: ["messageIds"],
          properties: {
            messageIds: { type: "array", minItems: 1, maxItems: 100, items: uuid },
          },
        },
        ChatMessageStatusUpdate: {
          type: "object",
          required: ["message_id", "delivery_status", "total_recipients", "delivered_count", "read_count"],
          properties: {
            message_id: uuid,
            delivery_status: { type: "string", enum: ["sent", "delivered", "read"] },
            total_recipients: { type: "integer", minimum: 0 },
            delivered_count: { type: "integer", minimum: 0 },
            read_count: { type: "integer", minimum: 0 },
          },
        },
        ChatMessageReceiptDetail: {
          type: "object",
          required: ["recipient_id", "name"],
          properties: {
            recipient_id: firebaseUid,
            name: { type: "string" },
            avatar: { type: "string", nullable: true },
            delivered_at: { ...dateTime, nullable: true },
            read_at: { ...dateTime, nullable: true },
          },
        },
        ChatMessageStatusListResponse: listResponse("ChatMessageStatusUpdate"),
        ChatMessageReceiptListResponse: listResponse("ChatMessageReceiptDetail"),
        ChatMessage: {
          type: "object",
          required: [
            "id",
            "outing_id",
            "sender_id",
            "message_type",
            "text",
            "sent_at"],
          properties: {
            id: uuid,
            outing_id: uuid,
            sender_id: firebaseUid,
            sender: { type: "string" },
            avatar: { type: "string", nullable: true },
            message_type: { type: "string", enum: ["text", "voice"] },
            text: { type: "string", maxLength: 2000 },
            audio_url: { type: "string", nullable: true, description: "Stable media://<id> reference for confirmed voice notes." },
            audio_duration_ms: { type: "integer", nullable: true },
            audio_waveform: { type: "array", nullable: true, items: { type: "integer", minimum: 0, maximum: 100 } },
            reply_to_message_id: { ...uuid, nullable: true },
            reply_to: { ...ref("ChatReplyPreview"), nullable: true },
            delivery_status: { type: "string", enum: ["sent", "delivered", "read"] },
            total_recipients: { type: "integer", minimum: 0 },
            delivered_count: { type: "integer", minimum: 0 },
            read_count: { type: "integer", minimum: 0 },
            client_message_id: { ...uuid, nullable: true },
            sent_at: dateTime,
          },
        },
        ChatMessageResponse: itemResponse("ChatMessage"),
        ChatMessageListResponse: {
          allOf: [listResponse("ChatMessage"), {
            type: "object", properties: { next_cursor: { ...uuid, nullable: true } },
          },
          ],
        },
        ChatRead: {
          type: "object",
          required: ["outing_id", "user_id", "last_read_at"],
          properties: {
            outing_id: uuid,
            user_id: firebaseUid,
            last_read_at: dateTime,
          },
        },
        ChatReadResponse: itemResponse("ChatRead"),
        NotificationPreferences: {
          type: "object",
          additionalProperties: false,
          properties: Object.fromEntries(
            [
              "pushEnabled",
              "chatMessages",
              "mentions",
              "mentionPriority",
              "groupEvents",
              "outings",
              "voting",
              "invitationNotifications",
              "smartMeetup",
              "reminders",
              "attendance",
              "lockScreenPreview",
            ].map((key) => [
              key,
              { type: "boolean", default: key !== "lockScreenPreview" },
            ]),
          ),
        },
        NotificationPreferencesResponse: itemResponse(
          "NotificationPreferences",
        ),
        NotificationSystemPayloadResult: {
          type: "object",
          required: ["available", "payload"],
          properties: {
            available: { type: "boolean" },
            payload: {
              type: "object",
              nullable: true,
              additionalProperties: true,
              properties: {
                notificationId: uuid,
                eventId: uuid,
                notificationType: { type: "string" },
            sessionId: { ...uuid, description: "Smart Meetup setup destination" },
            expiresAt: { ...dateTime, description: "Last valid time for a location setup request" },
                actionType: { type: "string" },
                createdAt: dateTime,
                recipientUserId: firebaseUid,
                groupId: { ...uuid, nullable: true },
                outingId: { ...uuid, nullable: true },
                invitationId: uuid,
                messageId: uuid,
                title: { type: "string" },
                body: { type: "string" },
              },
            },
          },
        },
        NotificationSystemPayloadResponse: itemResponse(
          "NotificationSystemPayloadResult",
        ),
        Notification: {
          type: "object",
          required: [
            "id",
            "user_id",
            "body",
            "type",
            "action_required",
            "is_read",
            "created_at",
          ],
          properties: {
            id: uuid,
            user_id: firebaseUid,
            body: { type: "string", maxLength: 500 },
            image_url: { type: "string", nullable: true },
            type: {
              type: "string",
              enum: ["outing", "group", "chat", "vote", "invitation", "system", "smart_meetup", "departure_reminder"],
            },
            eventType: { type: "string", enum: [...notificationEventTypes.filter(type => type !== "smart_meetup_changed"), "place_vote", "outing", "group", "chat", "vote", "invitation", "smart_meetup",
              ], description: "Specific event used by the inbox to select a destination",
            },
            messageId: { ...uuid, description: "Chat message targeted by the notification",
            },
            notificationId: uuid,
            eventId: uuid,
            notificationType: { type: "string" },
            sessionId: { ...uuid, description: "Smart Meetup setup destination" },
            expiresAt: { ...dateTime, description: "Last valid time for a location setup request" },
            invitationId: uuid,
            actionType: { type: "string", enum: ["open", "update"] },
            createdAt: dateTime,
            title: { type: "string", nullable: true },
            data: { type: "object", additionalProperties: true },
            outing_id: { ...uuid, nullable: true },
            group_id: { ...uuid, nullable: true },
            action_required: { type: "boolean" },
            is_read: { type: "boolean" },
            read_at: { ...dateTime, nullable: true },
            created_at: dateTime,
            updated_at: dateTime,
          },
        },
        NotificationResponse: itemResponse("Notification"),
        NotificationSyncCursor: {
          type: "string",
          pattern: "^(0|[1-9][0-9]{0,18})$",
          description: "Per-account committed cursor, serialized as a decimal string.",
        },
        NotificationSyncItem: {
          allOf: [
            { $ref: "#/components/schemas/Notification" },
            {
              type: "object",
              required: ["updated_at", "revision", "created_cursor"],
              properties: {
                revision: { $ref: "#/components/schemas/NotificationSyncCursor" },
                created_cursor: { $ref: "#/components/schemas/NotificationSyncCursor" },
              },
            },
          ],
        },
        NotificationSyncEvent: {
          type: "object",
          required: ["cursor", "kind", "user_id", "notification_id", "notification"],
          properties: {
            cursor: { $ref: "#/components/schemas/NotificationSyncCursor" },
            kind: { type: "string", enum: ["new", "updated", "deleted"] },
            user_id: firebaseUid,
            notification_id: uuid,
            notification: {
              type: "object",
              nullable: true,
              allOf: [{ $ref: "#/components/schemas/NotificationSyncItem" }],
              description: "Latest committed state. Null for a deletion tombstone.",
            },
          },
        },
        NotificationSyncPage: {
          type: "object",
          required: ["events", "cursor", "has_more"],
          properties: {
            events: { type: "array", items: { $ref: "#/components/schemas/NotificationSyncEvent" } },
            cursor: { $ref: "#/components/schemas/NotificationSyncCursor" },
            has_more: { type: "boolean" },
          },
        },
        NotificationSyncResponse: itemResponse("NotificationSyncPage"),
        NotificationListResponse: {
          allOf: [
            listResponse("Notification"),
            {
              type: "object",
              properties: {
                unreadCount: {
                  type: "integer",
                  minimum: 0,
                  description:
                    "All unread inbox rows owned by this UID, independent of pagination",
                },
                preferences: {
                  $ref: "#/components/schemas/NotificationPreferences",
                },
                pagination: { type: "object", required: ["limit", "nextCursor"], properties: { limit: { type: "integer", default: 20, maximum: 100 }, nextCursor: { type: "string", nullable: true },
                  },
                },
                next_cursor: {
                  type: "string", nullable: true,
                  description: "Opaque cursor for the next older page; null means no more rows.",
                },
              },
            },
          ],
        },
        MarkAllNotificationsReadResult: {
          type: "object",
          required: ["count"],
          properties: {
            count: {
              type: "integer",
              minimum: 0,
              description: "Number of notifications flipped from unread to read",
            },
          },
        },
        MarkAllNotificationsReadResponse: itemResponse(
          "MarkAllNotificationsReadResult",
        ),
        CreateOutingRequest: {
          type: "object",
          required: ["title"],
          description:
            "The server derives status from the initial candidates or fixed venue. Voting and confirmed outings require a schedule. A venue must have a catalog ID or a coordinate pair. A selected group requires active membership. Standalone special events require at least one registered invitee before publication. Type is derived from occasion.",
          properties: {
            create_request_key: { type: "string", maxLength: 80, description: "Creator-scoped idempotency key. Required for special-event phone invitations and recommended for group voting.",
            },
            initial_vote_options: {
              type: "array",
              minItems: 2,
              maxItems: 5,
              description: "Ordered candidates for a group outing with no fixed location. Saved atomically with the outing.",
              items: { $ref: "#/components/schemas/CreateVoteOptionRequest" },
            },
            smart_meetup_selection: {
              type: "object",
              additionalProperties: false,
              required: ["session_id", "calculation_id", "place_ids"],
              description: "Optional source validation for current Smart Meetup recommendations. Requires create_request_key and place IDs matching the fixed location or all initial vote options. Venue snapshots come from the catalog.",
              properties: {
                session_id: uuid,
                calculation_id: uuid,
                place_ids: { type: "array", minItems: 1, maxItems: 5, uniqueItems: true, items: uuid },
              },
            },
            guest_phones: { type: "array", maxItems: 50, items: { type: "string" }, description: "Opted-in special-event phone recipients. Registered recipients receive a pending in-app invitation.",
            },
            guest_user_ids: { type: "array", maxItems: 50, items: firebaseUid, description: "Registered invitee IDs for pending in-app invitations created with the outing." },
            guest_phones_whatsapp_opt_in: { type: "boolean", description: "Deprecated. Ignored. Only a signed inbound opt-in can authorize automated delivery.",
            },
            title: { type: "string", minLength: 3, maxLength: 20 },
            image_url: { type: "string", format: "uri", maxLength: 2048, deprecated: true, description: "Accepted for older clients. The server derives the cover from approved catalog venue images." },
            group_id: { ...uuid, nullable: true },
            occasion: { type: "string", enum: occasionEnum },
            scheduled_at: { ...dateTime, nullable: true },
            ends_at: {
              ...dateTime,
              nullable: true,
              description: "Must be later than scheduled_at. Defaults to scheduled_at + 6h for completion.",
            },
            location_category_id: { type: 'string', maxLength: 64, nullable:true },
            location_address: { type:'string',maxLength:500,nullable:true },
            location_place_id: { ...uuid, nullable: true },
            location_name: { type: "string", maxLength: 100, nullable: true },
            location_area: { type: "string", maxLength: 100, nullable: true },
            location_latitude: { type: "number", nullable: true },
            location_longitude: { type: "number", nullable: true },
            vote_deadline_hours: {
              type: "integer",
              minimum: 1,
              maximum: 168,
              nullable: true,
            },
            vote_ends_at: { ...dateTime, nullable: true, description: "Absolute ISO-8601 instant, future and strictly before scheduled_at when supplied. The wizard computes it at submission time; vote_deadline_hours is optional duration metadata (1–168).",
            },
          },
        },
        UpdateOutingRequest: {
          type: "object",
          description:
            "The existing group scope is immutable. An occasion change must continue to match the outing scope.",
          properties: {
            title: { type: "string", minLength: 3, maxLength: 20 },
            image_url: { type: "string", format: "uri", maxLength: 2048, deprecated: true, description: "Accepted for older clients. Venue media determines the outing cover." },
            group_id: { ...uuid, nullable: true },
            status: { type: "string", enum: outingStatusEnum },
            occasion: { type: "string", enum: occasionEnum },
            scheduled_at: { ...dateTime, nullable: true },
            ends_at: {
              ...dateTime,
              nullable: true,
              description: "Must be later than scheduled_at.",
            },
            location_category_id: { type: 'string', maxLength: 64, nullable:true },
            location_address: { type:'string',maxLength:500,nullable:true },
            location_place_id: { ...uuid, nullable: true },
            location_name: { type: "string", maxLength: 100, nullable: true },
            location_area: { type: "string", maxLength: 100, nullable: true },
            location_latitude: { type: "number", nullable: true },
            location_longitude: { type: "number", nullable: true },
            vote_deadline_hours: { type: "integer", minimum: 1, maximum: 168, nullable: true,
            },
            vote_ends_at: { ...dateTime, nullable: true },
          },
        },
        Outing: {
          type: "object",
          properties: {
            id: uuid,
            title: { type: "string", maxLength: 20 },
            image_url: { type: "string" },
            group_id: { ...uuid, nullable: true },
            created_by: firebaseUid,
            status: { type: "string", enum: outingStatusEnum },
            type: { type: "string", enum: outingTypeEnum },
            occasion: { type: "string", enum: occasionEnum },
            scheduled_at: { ...dateTime, nullable: true },
            ends_at: { ...dateTime, nullable: true },
            location_category_id: { type: 'string', maxLength: 64, nullable:true },
            location_address: { type:'string',maxLength:500,nullable:true },
            location_place_id: { ...uuid, nullable: true },
            location_name: { type: "string", nullable: true },
            location_area: { type: "string", nullable: true },
            location_latitude: { type: "number", nullable: true },
            location_longitude: { type: "number", nullable: true },
            vote_deadline_hours: { type: "integer", minimum: 1, maximum: 168, nullable: true,
            },
            vote_ends_at: { ...dateTime, nullable: true },
            vote_closed_at: { ...dateTime, nullable: true },
            vote_close_reason: {
              type: "string",
              enum: [
                "all_voted",
                "deadline",
                "unique_winner",
                "tie",
                "tie_break",
                "owner_confirmed",
                "zero_votes",
                "cancelled",
              ],
              nullable: true,
            },
            travel_input_version: { type: "integer", minimum: 1 },
            winning_option_id: { ...uuid, nullable: true },
            created_at: dateTime,
            updated_at: dateTime,
          },
        },
        OutingResponse: itemResponse("Outing"),
        OutingListResponse: listResponse("Outing"),
        CurrentUserOutingListResponse: {
          allOf: [ref("OutingListResponse"), {
            type: "object",
            properties: {
              voting_details: {
                type: "object",
                description: "Current-round details keyed by voting outing ID. Present when include_voting is true.",
                additionalProperties: {
                  type: "object",
                  required: ["voting", "attendance"],
                  properties: {
                    attendance: {
                      type: "array", nullable: true, items: ref("AttendanceRosterEntry"),
                      description: "Null when the caller can read the outing but cannot participate.",
                    },
                    voting: {
                      type: "object",
                      required: ["current_round", "voting_state", "isClosed", "can_resolve_tie", "tiedOptionIds",
                        "options", "my_option_ids", "voted_count", "eligible_voter_count"],
                      properties: {
                        current_round: { type: "object", nullable: true, properties: { round_number: { type: "integer" } } },
                        voting_state: { type: "string", enum: ["active", "revote_active", "tie_pending", "confirmed"] },
                        isClosed: { type: "boolean" },
                        can_resolve_tie: { type: "boolean" },
                        tiedOptionIds: { type: "array", items: uuid },
                        options: { type: "array", items: { allOf: [ref("VoteOption"), {
                          type: "object", properties: { vote_count: { type: "integer" } },
                        }] } },
                        my_option_ids: { type: "array", items: uuid },
                        voted_count: { type: "integer" },
                        eligible_voter_count: { type: "integer" },
                      },
                    },
                  },
                },
              },
            },
          }],
        },
        AttendanceRequest: {
          type: "object",
          required: ["status"],
          properties: {
            status: { type: "string", enum: attendanceEnum },
          },
        },
        Attendance: {
          type: "object",
          required: ["outing_id", "user_id", "status", "updated_at"],
          properties: {
            outing_id: uuid,
            user_id: firebaseUid,
            status: { type: "string", enum: attendanceEnum },
            updated_at: dateTime,
          },
        },
        AttendanceRosterEntry: {
          type: "object", required: ["outing_id", "user_id", "status", "updated_at", "users"],
          properties: {
            outing_id: uuid, user_id: firebaseUid,
            status: { type: "string", enum: [...attendanceEnum, "no_response"],
            },
            updated_at: { ...dateTime, nullable: true },
            users: { type: "object", properties: { name: { type: "string" }, image_url: { type: "string", nullable: true },
              },
            },
          },
        },
        AttendanceSummary: {
          type: "object",
          properties: {
            my_response: { type: "string", enum: [...attendanceEnum, "no_response"],
            },
            summary: {
              type: "object",
              properties: {
                going: { type: "integer" },
                maybe: { type: "integer" },
                not_going: { type: "integer" },
                no_response: { type: "integer" },
              },
            },
          },
        },
        AttendanceResponse: {
          allOf: [itemResponse("Attendance"), ref("AttendanceSummary"), {
            type: "object", properties: { items: { type: "array", items: ref("AttendanceRosterEntry") },
              },
          },
          ],
        },
        AttendanceListResponse: {
          allOf: [listResponse("AttendanceRosterEntry"), ref("AttendanceSummary"),
          ],
        },
        AddGuestRequest: {
          type: "object",
          required: ["user_id"],
          properties: { user_id: firebaseUid },
        },
        Guest: {
          type: "object",
          required: ["outing_id", "user_id", "invited_at"],
          properties: {
            users: { type: "object", properties: { name: { type: "string" }, image_url: { type: "string", nullable: true },
              },
            },
            status: { type: "string", enum: invitationStatusEnum },
            outing_id: uuid,
            user_id: firebaseUid,
            invited_at: dateTime,
          },
        },
        GuestResponse: itemResponse("Guest"),
        GuestListResponse: listResponse("Guest"),
        CreateVoteOptionRequest: {
          type: "object",
          required: ["label"],
          description: "Supply a discoverable catalog place ID or both valid coordinates. Linked options use a catalog snapshot and approved venue media.",
          properties: {
            place_id: { ...uuid, nullable: true },
            label: { type: "string", minLength: 1, maxLength: 100 },
            category_id: {type:'string',maxLength:64},
            address: {type:'string',maxLength:500},
            area: { type: "string", maxLength: 100 },
            image_url: { type: "string", format: "uri", maxLength: 2048, deprecated: true, description: "Option media is derived from the catalog venue." },
            vibe: { type: "string", enum: vibeEnum },
            latitude: { type: "number", nullable: true },
            longitude: { type: "number", nullable: true },
            sort_order: { type: "integer" },
          },
        },
        VoteOption: {
          type: "object",
          properties: {
            id: uuid,
            outing_id: uuid,
            place_id: { ...uuid, nullable: true },
            label: { type: "string" },
            category_id: {type:'string',nullable:true},
            address: {type:'string',nullable:true},
            area: { type: "string" },
            image_url: { type: "string" },
            vibe: { type: "string", enum: vibeEnum },
            latitude: { type: "number", nullable: true },
            longitude: { type: "number", nullable: true },
            sort_order: { type: "integer" },
          },
        },
        VoteOptionResponse: itemResponse("VoteOption"),
        VoteOptionListResponse: listResponse("VoteOption"),
        CastVoteRequest: {
          type: "object",
          required: ["option_id"],
          properties: { option_id: uuid, round_number: { type: "integer", minimum: 1 } },
        },
        Vote: {
          type: "object",
          required: ["outing_id", "user_id", "option_id", "created_at"],
          properties: {
            outing_id: uuid,
            user_id: firebaseUid,
            option_id: uuid,
            round_number: { type: "integer", minimum: 1 },
            created_at: dateTime,
          },
        },
        VoteResolution: {
          type: "object",
          required: ["outing", "outcome"],
          properties: {
            outing: ref("Outing"),
            outcome: { type: "string", enum: ["confirmed", "tie", "cancelled", "still_open"],
            },
            winningOptionId: uuid,
            outing_id: uuid,
            confirmed_location_id: { ...uuid, nullable: true, description: "Catalog location ID when available; winningOptionId is the outing option ID" },
            voting_state: { type: "string", enum: ["confirmed"] },
            resolution_method: { type: "string", nullable: true },
            confirmed_location: ref("VoteOption"),
            tiedOptionIds: { type: "array", items: uuid },
          },
        },
        VoteResolutionResponse: itemResponse("VoteResolution"),
        BallotResponse: envelope({
          type: "object", required: ["votes", "resolution"], properties: {
            votes: { type: "array", items: ref("Vote") },
            resolution: { oneOf: [ref("VoteResolution"), { type: "object", nullable: true, enum: [null] },
              ],
            },
          },
        }),
        CastVoteResponse: envelope({
          type: "object",
          required: ["vote", "resolution"],
          properties: {
            vote: ref("Vote"),
            resolution: { oneOf: [ref("VoteResolution"), { type: "object", nullable: true, enum: [null] },
              ],
            },
          },
        }),
        VotingStateResponse: envelope({
          type: "object",
          required: ["outing_id", "outing", "voting_state", "current_round", "can_resolve_tie", "options", "votes", "tiedOptionIds", "isTied", "isClosed", "my_option_ids", "voted_count",
          ],
          properties: {
            outing_id: uuid,
            outing: ref("Outing"),
            voting_state: { type: "string", enum: ["active", "tie_pending", "revote_active", "confirmed", "cancelled"] },
            can_resolve_tie: { type: "boolean" },
            resolution_method: { type: "string", nullable: true },
            current_round: { type: "object", nullable: true, description: "Absent for fixed venues without a ballot. The ID is a stable projection of the outing and its round number.", properties: { id: uuid, round_number: { type: "integer" }, starts_at: dateTime, ends_at: dateTime, status: { type: "string" } } },
            confirmed_location: { allOf: [ref("VoteOption")], nullable: true },
            options: { type: "array", items: { allOf: [ref("VoteOption"), {
              type: "object", properties: { vote_count: { type: "integer" } },
            },
                ],
              },
            },
            my_option_id: { ...uuid, nullable: true },
            my_option_ids: { type: "array", uniqueItems: true, items: uuid },
            voted_count: { type: "integer" },
            eligible_voter_count: { type: "integer" },
            votes: { type: "array", items: ref("Vote") },
            tiedOptionIds: { type: "array", items: uuid },
            isTied: { type: "boolean" },
            isClosed: { type: "boolean" },
          },
        }),
        OutingArrivalsResponse: envelope({
          type: "object",
          required: ["arrivals", "open"],
          properties: {
            open: { type: "boolean" },
            closes_at: { ...dateTime, nullable: true },
            radius_meters: { type: "number" },
            opens_at: { ...dateTime, nullable: true },
            max_accuracy_meters: { type: "number" },
            venue: {
              type: "object", nullable: true,
              properties: { latitude: { type: "number" }, longitude: { type: "number" },
              },
            },
            automatic_eligible: { type: "boolean", enum: [true] },
            can_confirm_arrivals: { type: "boolean" },
            total_confirmed: { type: "integer" },
            unconfirmed: { type: "array", items: {
              type: "object", properties: { id: firebaseUid, name: { type: "string" } },
            },
            },
            arrivals: {
              type: "array",
              items: {
                type: "object",
                required: ["user_id", "name", "arrived_at"],
                properties: {
                  user_id: firebaseUid,
                  name: { type: "string" },
                  arrived_at: dateTime,
                  verification_method: { type: "string", enum: ["legacy", "manual_gps", "automatic_gps", "gps"],
                  },
                },
              },
            },
          },
        }),
        OutingArrivalResponse: envelope({
          type: "object",
          required: ["arrived"],
          properties: { arrived: { type: "boolean" } },
        }),
        PasswordUpdateResponse: envelope({
          type: "object",
          required: ["updated"],
          properties: { updated: { type: "boolean", enum: [true] } },
        }),
        PasswordVerificationResponse: envelope({
          type: "object",
          required: ["verified"],
          properties: { verified: { type: "boolean", enum: [true] } },
        }),
        RegisteredFcmTokenResponse: envelope({
          type: "object",
          required: ["user_id", "token", "platform"],
          properties: {
            user_id: firebaseUid,
            token: { type: "string" },
            platform: { type: "string", nullable: true },
          },
        }),
        UnregisteredFcmTokenResponse: envelope({
          type: "object",
          required: ["deleted"],
          properties: { deleted: { type: "integer", minimum: 0 } },
        }),
        SavedPlace: {
          type: "object",
          required: ["user_id", "place_id", "saved_at"],
          properties: { user_id: firebaseUid, place_id: uuid, saved_at: dateTime,
          },
        },
        SavedPlaceResponse: itemResponse("SavedPlace"),
        SavedPlaceListResponse: listResponse("SavedPlace"),
        VoteResponse: itemResponse("Vote"),
        VoteListResponse: listResponse("Vote"),
        OutingDraftRequest: {
          type: "object",
          properties: {
            title: { type: "string", maxLength: 20 },
            image_url: { type: "string", format: "uri", maxLength: 2048 },
            group_id: { ...uuid, nullable: true },
            occasion: { type: "string", enum: occasionEnum },
            special_event: { type: "boolean" },
            vibe: { type: "string", enum: vibeEnum },
            scheduled_date: {
              type: "string",
              format: "date-time",
              nullable: true,
              description: "Coerced to a date. Date-only strings are accepted.",
            },
            scheduled_hour: {
              type: "integer",
              minimum: 0,
              maximum: 23,
              nullable: true,
            },
            scheduled_minute: {
              type: "integer",
              minimum: 0,
              maximum: 59,
              nullable: true,
            },
            location_name: { type: "string", maxLength: 100, nullable: true },
            location_area: { type: "string", maxLength: 100, nullable: true },
            location_latitude: { type: "number", nullable: true },
            location_longitude: { type: "number", nullable: true },
            let_vote: { type: "boolean" },
            vote_deadline_hours: { type: "integer", minimum: 1, maximum: 168, nullable: true,
            },
            guest_ids: {
              description: "Stored as JSON. Typically an array of user ids.",
            },
            selected_places: {
              description: "Stored as JSON. Typically an array of place selections.",
            },
          },
        },
        OutingDraft: {
          type: "object",
          properties: {
            id: uuid,
            user_id: firebaseUid,
            title: { type: "string" },
            image_url: { type: "string" },
            group_id: { ...uuid, nullable: true },
            occasion: { type: "string", enum: occasionEnum },
            special_event: { type: "boolean" },
            vibe: { type: "string", enum: vibeEnum },
            scheduled_date: { type: "string", format: "date-time", nullable: true,
            },
            scheduled_hour: { type: "integer", nullable: true },
            scheduled_minute: { type: "integer", nullable: true },
            location_name: { type: "string", nullable: true },
            location_area: { type: "string", nullable: true },
            location_latitude: { type: "number", nullable: true },
            location_longitude: { type: "number", nullable: true },
            let_vote: { type: "boolean" },
            vote_deadline_hours: { type: "integer", minimum: 1, maximum: 168, nullable: true,
            },
            guest_ids: {},
            selected_places: {},
            updated_at: dateTime,
            created_at: dateTime,
          },
        },
        OutingDraftResponse: itemResponse("OutingDraft"),
        OutingDraftListResponse: listResponse("OutingDraft"),
        SavedOuting: {
          type: "object",
          required: ["user_id", "outing_id", "saved_at"],
          properties: {
            user_id: firebaseUid,
            outing_id: uuid,
            saved_at: dateTime,
          },
        },
        SavedOutingResponse: itemResponse("SavedOuting"),
        SavedOutingListResponse: listResponse("SavedOuting"),
        CreatePlaceRequest: {
          type: "object",
          required: ["name"],
          properties: {
            name: { type: "string", minLength: 1, maxLength: 100 },
            area: { type: "string", maxLength: 100 },
            vibe: { type: "string", enum: vibeEnum },
            description: { type: "string", maxLength: 1000 },
            cover_image_url: { type: "string", format: "uri", maxLength: 2048 },
            price_level: { type: "string", enum: priceLevelEnum },
            price_min: { type: "number", minimum: 0, nullable: true },
            price_max: { type: "number", minimum: 0, nullable: true },
            currency: { type: "string", minLength: 3, maxLength: 3, example: "EGP",
            },
            latitude: { type: "number", nullable: true },
            longitude: { type: "number", nullable: true },
            featured: { type: "boolean" },
          },
        },
        UpdatePlaceRequest: {
          type: "object",
          description: "Any subset of the create-place fields.",
          properties: {
            name: { type: "string", minLength: 1, maxLength: 100 },
            area: { type: "string", maxLength: 100 },
            vibe: { type: "string", enum: vibeEnum },
            description: { type: "string", maxLength: 1000 },
            cover_image_url: { type: "string", format: "uri", maxLength: 2048 },
            price_level: { type: "string", enum: priceLevelEnum },
            price_min: { type: "number", minimum: 0, nullable: true },
            price_max: { type: "number", minimum: 0, nullable: true },
            currency: { type: "string", minLength: 3, maxLength: 3 },
            latitude: { type: "number", nullable: true },
            longitude: { type: "number", nullable: true },
            featured: { type: "boolean" },
          },
        },
        Place: {
          type: "object",
          properties: {
            id: uuid,
            name: { type: "string" },
            area: { type: "string" },
            vibe: { type: "string", enum: vibeEnum },
            description: { type: "string" },
            cover_image_url: { type: "string" },
            price_level: { type: "string", enum: priceLevelEnum },
            price_min: {
              type: "string",
              nullable: true,
              description: "Decimal serialized as a string",
              example: "50.00",
            },
            price_max: {
              type: "string",
              nullable: true,
              description: "Decimal serialized as a string",
            },
            currency: { type: "string", example: "EGP" },
            latitude: { type: "number", nullable: true },
            longitude: { type: "number", nullable: true },
            featured: { type: "boolean" },
            is_active: {
              type: "boolean",
              description: "Inactive places are hidden from listings and nearby search",
            },
            created_at: dateTime,
            updated_at: dateTime,
          },
        },
        PlaceResponse: itemResponse("Place"),
        PlaceListResponse: listResponse("Place"),
        NearbyPlace: {
          type: "object",
          properties: {
            id: uuid,
            name: { type: "string" },
            area: { type: "string" },
            vibe: { type: "string", enum: vibeEnum },
            cover_image_url: { type: "string" },
            price_level: { type: "string", enum: priceLevelEnum },
            price_min: { type: "string", nullable: true },
            price_max: { type: "string", nullable: true },
            currency: { type: "string", example: "EGP" },
            latitude: { type: "number" },
            longitude: { type: "number" },
            distance_km: { type: "number", example: 1.73 },
          },
        },
        NearbyPlaceListResponse: listResponse("NearbyPlace"),
        UpsertPlaceHourRequest: {
          type: "object",
          required: ["day"],
          description:
            "When is_closed is false or omitted, opens_at and closes_at are required (HH:mm, HH:mm:ss, or ISO datetime). When is_closed is true, times are cleared.",
          properties: {
            day: { type: "string", enum: weekdayEnum },
            opens_at: {
              type: "string",
              nullable: true,
              example: "09:00:00",
              description: "HH:mm, HH:mm:ss, or ISO datetime",
            },
            closes_at: {
              type: "string",
              nullable: true,
              example: "23:00:00",
              description: "HH:mm, HH:mm:ss, or ISO datetime",
            },
            is_closed: { type: "boolean" },
          },
        },
        PlaceHour: {
          type: "object",
          properties: {
            id: uuid,
            place_id: uuid,
            day: { type: "string", enum: weekdayEnum },
            opens_at: { type: "string", nullable: true, example: "09:00:00" },
            closes_at: { type: "string", nullable: true, example: "23:00:00" },
            is_closed: { type: "boolean" },
          },
        },
        PlaceHourResponse: itemResponse("PlaceHour"),
        PlaceHourListResponse: listResponse("PlaceHour"),
        CreatePlaceImageRequest: {
          type: "object",
          required: ["image_url"],
          properties: {
            image_url: { type: "string", format: "uri", maxLength: 2048 },
            caption: { type: "string", maxLength: 200, nullable: true },
            sort_order: { type: "integer" },
          },
        },
        PlaceImage: {
          type: "object",
          properties: {
            id: uuid,
            place_id: uuid,
            image_url: { type: "string" },
            caption: { type: "string", nullable: true },
            sort_order: { type: "integer" },
          },
        },
        PlaceImageResponse: itemResponse("PlaceImage"),
        PlaceImageListResponse: listResponse("PlaceImage"),
        CreatePlacePriceRequest: {
          type: "object",
          required: ["label", "amount"],
          properties: {
            label: { type: "string", minLength: 1, maxLength: 80 },
            amount: { type: "number", minimum: 0 },
            currency: { type: "string", minLength: 3, maxLength: 3, example: "EGP",
            },
          },
        },
        PlacePrice: {
          type: "object",
          properties: {
            id: uuid,
            place_id: uuid,
            label: { type: "string" },
            amount: {
              type: "string",
              description: "Decimal serialized as a string",
              example: "120.00",
            },
            currency: { type: "string", example: "EGP" },
          },
        },
        PlacePriceResponse: itemResponse("PlacePrice"),
        PlacePriceListResponse: listResponse("PlacePrice"),
        MediaUploadRequest: {
          type: "object",
          required: ["purpose", "mime_type", "file_size"],
          properties: {
            purpose: {
              type: "string",
              enum: ["profile", "group", "outing", "place", "chat", "review"],
              description:
                "Drives visibility (place is public, everything else private) and object-key layout.",
            },
            mime_type: {
              type: "string",
              enum: ["image/jpeg", "image/png", "image/webp", "image/gif"],
            },
            file_size: {
              type: "integer",
              minimum: 1,
              maximum: 10485760,
              description: "Bytes. Server re-verifies the real size on confirm.",
            },
            entity_id: {
              ...uuid,
              nullable: true,
              description:
                "Use a group or outing UUID when attaching its cover. Required for chat (outing UUID) and review photos (place UUID).",
            },
            media_id: {
              ...uuid,
              nullable: true,
              description:
                "Re-issue a fresh presigned PUT URL for a still-pending asset (expired URL retry).",
            },
          },
        },
        MediaSignedUrlsRequest: {
          type: "object",
          required: ["media_ids"],
          properties: {
            media_ids: {
              type: "array",
              minItems: 1,
              maxItems: 50,
              items: uuid,
            },
          },
        },
        MediaUploadIntentData: {
          type: "object",
          properties: {
            media_id: uuid,
            object_key: { type: "string", example: "profiles/2026-11/uuid.jpg",
            },
            bucket: { type: "string" },
            visibility: { type: "string", enum: ["public", "private"] },
            status: { type: "string", enum: ["pending", "ready", "failed"] },
            upload_url: {
              type: "string",
              format: "uri",
              description:
                "Presigned PUT URL. Send the file bytes directly; do not add the Firebase Authorization header.",
            },
            upload_expires_at: dateTime,
            media_reference: {
              type: "string",
              example: "media://0f8fad5b-d9cb-469f-a165-70867728950e",
              description:
                "Stable reference to store in an entity image field (group/outing/profile) after confirm.",
            },
          },
        },
        MediaUploadIntentResponse: envelope(ref("MediaUploadIntentData")),
        MediaAssetData: {
          type: "object",
          properties: {
            media_id: uuid,
            object_key: { type: "string" },
            visibility: { type: "string", enum: ["public", "private"] },
            status: { type: "string", enum: ["pending", "ready", "failed"] },
            file_size: { type: "integer" },
            media_reference: { type: "string", example: "media://0f8fad5b-d9cb-469f-a165-70867728950e",
            },
            verified_at: { ...dateTime, nullable: true },
          },
        },
        MediaAssetResponse: envelope(ref("MediaAssetData")),
        MediaUrlData: {
          type: "object",
          properties: {
            media_id: uuid,
            object_key: { type: "string" },
            url: {
              type: "string",
              format: "uri",
              description:
                "Permanent CDN URL for public assets; short-lived signed GET URL for private assets.",
            },
            visibility: { type: "string", enum: ["public", "private"] },
            expires_at: {
              ...dateTime,
              nullable: true,
              description: "Null for public CDN URLs.",
            },
          },
        },
        MediaUrlResponse: envelope(ref("MediaUrlData")),
        MediaUrlListResponse: envelope({
          type: "array",
          items: ref("MediaUrlData"),
        }),
        MediaDeletedData: {
          type: "object",
          properties: {
            deleted: { type: "boolean" },
            media_id: uuid,
          },
        },
        MediaDeletedResponse: envelope(ref("MediaDeletedData")),
      },
    },
  },
  apis: annotationGlobs(),
};

export const swaggerSpec = swaggerJsdoc(swaggerOptions);
extendPlacesOpenApi(swaggerSpec);
extendPlaceReviewsOpenApi(swaggerSpec as Parameters<typeof extendPlaceReviewsOpenApi>[0]);
extendContributionsOpenApi(swaggerSpec as Parameters<typeof extendContributionsOpenApi>[0]);

// Shared /api middleware applies this response to every HTTP API operation.
extendSavedLocationsOpenApi(swaggerSpec as Parameters<typeof extendSavedLocationsOpenApi>[0]);
extendLocationPrivacyOpenApi(swaggerSpec as Parameters<typeof extendLocationPrivacyOpenApi>[0]);
extendMeetupOpenApi(swaggerSpec as Parameters<typeof extendMeetupOpenApi>[0]);

extendSettings(swaggerSpec as Parameters<typeof extendSettings>[0]);
extendRoutePreviewOpenApi(swaggerSpec as Parameters<typeof extendRoutePreviewOpenApi>[0]);
extendLocationTravelNotificationOpenApi(swaggerSpec as Parameters<typeof extendLocationTravelNotificationOpenApi>[0]);

const generated = swaggerSpec as { paths?: Record<string, Record<string, { parameters?: unknown[]; responses?: Record<string, unknown> }>> };

const probeResponse = (description: string, status: string) => ({
  description,
  content: { "application/json": { schema: {
    type: "object", required: ["success", "status"],
    properties: { success: { type: "boolean" }, status: { type: "string", example: status } },
  } } },
});
import {whatsAppPaths} from "./whatsapp-openapi.js";
Object.assign(generated.paths ?? {}, whatsAppPaths, {
  "/health/live": { get: { tags: ["System"], operationId: "getLiveness", security: [],
    summary: "Check process liveness", responses: { "200": probeResponse("API process is listening", "live") } } },
  "/health/ready": { get: { tags: ["System"], operationId: "getReadiness", security: [],
    summary: "Check API readiness", responses: {
      "200": probeResponse("API dependencies are ready", "ready"),
      "503": probeResponse("The API is temporarily unavailable", "unavailable"),
    } } },
});
for (const [route, item] of Object.entries(generated.paths ?? {})) {
  if (!route.startsWith("/api/")) continue;
  for (const [method, operation] of Object.entries(item)) {
    if (!["get", "post", "put", "patch", "delete"].includes(method)) continue;
    operation.parameters ??= [];
    operation.parameters.push({
      name: "X-Firebase-AppCheck", in: "header", required: process.env.APP_CHECK_MODE === "enforce",
      schema: { type: "string" }, description: "Firebase App Check proof. Required during enforcement in addition to any user authentication.",
    });
    operation.responses ??= {};
    operation.responses["401"] ??= { description: "Invalid session or required app verification missing or invalid" };
    if (method !== "get" && method !== "delete") {
      operation.responses["413"] ??= { description: "Request body exceeds the configured limit" };
      operation.responses["415"] ??= { description: "Unsupported request body encoding" };
    }
    operation.responses["429"] ??= { $ref: "#/components/responses/TooManyRequests",
    };
  }
}

for (const item of Object.values(generated.paths ?? {})) {
  for (const operation of Object.values(item)) {
    for (const response of Object.values(operation.responses ?? {})) {
      if (!response || typeof response !== "object" || "$ref" in response) continue;
      const target = response as {headers?: Record<string,unknown>};
      target.headers ??= {};
      target.headers["X-Request-ID"] = {description:"Server-generated support reference",schema:{type:"string",format:"uuid"}};
    }
  }
}
