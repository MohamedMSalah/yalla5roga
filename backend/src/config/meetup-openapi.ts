import { transportation_mode } from "@prisma/client";
import { catalogExplanationCodes } from "../types/meetups/meetup-result.js";
import { travelEstimateStatuses } from "../types/routing/routing-provider.js";
import { discoveryStages } from "../types/meetups/meetup-discovery.js";
import {
  defaultMeetupPreferences, minimumRatings, OptimizationPriority,
  searchRegionIdPattern, selectableBudgetLevels,
} from "../types/meetups/meetup-preferences.js";

type Schema = Record<string, unknown>;
// The existing mobile contract uses these values independently of storage enums.
const sessionStatuses = ["ACTIVE", "COMPLETED", "CANCELLED", "EXPIRED"];
const calculationStatuses = [
  "ROUTING_UNAVAILABLE", "INSUFFICIENT_DATA", "QUEUED", "CALCULATING", "READY",
  "PARTIAL", "STALE", "FAILED", "NO_MATCHING_VENUES",
];
const searchStatuses = [
  "RUNNING", "COMPLETED", "PARTIAL", "EXHAUSTED", "TEMPORARY_ROUTING_FAILURE",
  "FAILED", "CANCELLED", "LIMIT_REACHED", "SUPERSEDED", "EXPIRED",
];
export function extendMeetupOpenApi(spec: {
  paths: Record<string, Record<string, Schema>>;
  components: { schemas: Record<string, Schema> };
}) {
  const uuid = { type: "string", format: "uuid" };
  const flag = { type: "boolean" };
  const count = { type: "integer", minimum: 0 };
  const choices = (values: readonly string[]) => ({ type: "string", enum: [...values] });
  const object = (properties: Record<string, Schema>, required = Object.keys(properties)) =>
    ({ type: "object", properties, required, additionalProperties: false });
  const ref = (name: string) => ({ $ref: "#/components/schemas/" + name });
  const participant = object({ display_name: { type: "string" }, is_self: flag,
    status: choices(["READY", "SETUP_REQUIRED"]), district: { type: "string", nullable: true },
    request_target_user_id: { type: "string", maxLength: 128 },
  }, ["display_name", "is_self", "status", "district"]);
  const readiness = object({ intended: count, usable: count, requiring_setup: count,
    status: choices(["READY", "PARTIAL", "INSUFFICIENT_DATA"]), participants: { type: "array", items: participant } });
  const optimization = choices(["BALANCED", "SHORTEST_TOTAL_TIME"]);
  spec.components.schemas.MeetupReadiness = readiness;
  const unique = (items: Schema) => ({ type: "array", items, uniqueItems: true });
  const ratings = { type: "number", enum: minimumRatings };
  const budgets = choices(selectableBudgetLevels);
  const priorities = choices(Object.values(OptimizationPriority));
  const categoryId = { type: "string", minLength: 1, maxLength: 64 };
  const cityId = { type: "string", pattern: searchRegionIdPattern.source,
    description: "ISO 3166-2 governorate identifier from the active filter options, e.g. EG-C or EG-GZ." };
  const preferences = ref("MeetupPreferences");
  spec.components.schemas.MeetupPreferences = {
    ...object({
      cityIds: unique(cityId),
      categoryIds: unique(categoryId),
      budgetLevels: unique(budgets),
      minimumRating: { ...ratings, nullable: true, enum: [...minimumRatings, null] },
      additionalPriorities: unique(priorities),
      plannedMeetupAt: { type: "string", format: "date-time", nullable: true },
      requireOpenAtMeetupTime: flag,
    }),
    example: defaultMeetupPreferences(),
  };
  spec.components.schemas.MeetupPreferencesUpdate = {
    ...spec.components.schemas.MeetupPreferences,
    example: { ...defaultMeetupPreferences(), cityIds: ["EG-C", "EG-GZ"] },
    properties: {
      ...spec.components.schemas.MeetupPreferences.properties as Record<string, Schema>,
      cityIds: { ...unique(cityId), minItems: 1 },
    },
  };
  const categoryName = { type: "string" };
  spec.components.schemas.MeetupFilterOptions = object({
    categories: unique(object({ id: categoryId, name_ar: categoryName, name_en: categoryName })),
    cities: unique(object({ id: cityId, name_ar: categoryName, name_en: categoryName })),
    budgetLevels: unique(budgets), minimumRatings: unique(ratings), additionalPriorities: unique(priorities), defaults: preferences,
  });
  const sessionFields = { id: uuid, outing_id: { ...uuid, nullable: true }, status: choices(sessionStatuses),
    calculation_status: choices(calculationStatuses), input_version: { type: "integer", minimum: 1 },
    expires_at: { type: "string", format: "date-time" }, optimization, preferences, can_manage: flag,
    readiness: { ...readiness, nullable: true } };
  spec.components.schemas.GroupMeetupSession = object({ ...sessionFields, session_type: choices(["GROUP"]), group_id: uuid });
  const nullableString = { type: "string", nullable: true };
  const mode = { ...choices(Object.values(transportation_mode)), nullable: true };
  const coordinate = (max: number) => ({ type: "number", minimum: -max, maximum: max });
  const manualFields = {
    display_name: { ...nullableString, minLength: 1, maxLength: 60 },
    approximate_area: { ...nullableString, minLength: 1, maxLength: 96,
      description: "Accepted for compatibility. Database V2 does not persist this free-text label." },
    latitude: coordinate(90), longitude: coordinate(180), transportation_mode: mode,
  };
  spec.components.schemas.StandaloneMeetupParticipant = object({
    ...manualFields, id: uuid, participant_type: choices(["OWNER", "MANUAL"]),
    approximate_area: { ...nullableString, description: "Always null for Database V2 meetup participants." },
    latitude: { ...manualFields.latitude, nullable: true }, longitude: { ...manualFields.longitude, nullable: true },
  });
  const standaloneParticipants = { type: "array", items: ref("StandaloneMeetupParticipant") };
  const absentId = { ...uuid, nullable: true, enum: [null] };
  spec.components.schemas.StandaloneMeetupSession = object({
    ...sessionFields, session_type: choices(["STANDALONE"]), group_id: absentId, outing_id: absentId,
    standalone_participants: standaloneParticipants, manual_participant_limit: { type: "integer", minimum: 1, maximum: 30 },
  });
  const groupSession = ref("GroupMeetupSession");
  const standaloneSession = ref("StandaloneMeetupSession");
  const session = { oneOf: [groupSession, standaloneSession] };
  function operation(operationId: string, summary: string, params: string[], data: Schema, body?: Schema,
    required = false, status = 200) {
    const responses: Record<string, Schema> = { [status]: { description: "Current private state", content: {
      "application/json": { schema: object({ success: flag, data }) },
    } } };
    for (const [code, name] of Object.entries({ 400: "BadRequest", 401: "Unauthorized", 403: "Forbidden",
      404: "NotFound", 409: "Conflict", 500: "InternalServerError" })) responses[code] = { $ref: "#/components/responses/" + name };
    return { operationId, summary, tags: ["Smart Meetup"], security: [{ bearerAuth: [] }],
      parameters: params.map(name => ({ in: "path", name, required: true, schema: uuid })), responses,
      ...(body && { requestBody: { required, content: { "application/json": { schema: body } } } }) };
  }
  const path = "/api/smart-meetups/{sessionId}";
  const bySession = ["sessionId"];
  const byParticipant = ["sessionId", "participantId"];
  const overrideSources = ["DEFAULT", "PERSONAL_LOCATION", "SAVED_PLACE", "MANUAL_POINT"];
  const latitude = coordinate(90);
  const longitude = coordinate(180);
  const dateTime = { type: "string", format: "date-time", nullable: true };
  const version = { type: "integer", minimum: 1 };
  const rank = { type: "integer", minimum: 1, maximum: 10 };
  spec.components.schemas.MeetupPlaceSummary = object({
    id: uuid, branch_id: uuid, brand_id: { ...uuid, nullable: true }, brand_name: nullableString,
    branch_name: nullableString, branch_count: count, name: { type: "string" }, name_ar: nullableString,
    name_en: nullableString, area: { type: "string" }, address: nullableString, category_id: nullableString,
    vibe: { type: "string" }, vibes: unique({ type: "string" }), status: choices(["active"]),
    latitude, longitude, price_level: nullableString, cover_image_url: { type: "string" }, source: { type: "string" },
    city: object({ id: cityId, name_ar: categoryName, name_en: categoryName }),
  });
  const measurement = { type: "number", minimum: 0, nullable: true };
  spec.components.schemas.MeetupRecommendation = object({
    placeId: uuid, place: ref("MeetupPlaceSummary"), rank,
    averageRating: { type: "number", minimum: 1, maximum: 5, nullable: true }, ratingCount: count,
    budgetLevel: choices([...selectableBudgetLevels, "UNKNOWN"]),
    explanationCodes: unique(choices([...catalogExplanationCodes])),
    discoveryBatchId: uuid,
    travelEstimates: { ...unique(ref("MeetupTravelEstimate")), maxItems: 1, description: "Caller-only estimate." },
    myTravelTimeSeconds: measurement, myRoadDistanceMeters: measurement,
    estimateStatus: choices([...travelEstimateStatuses]),
  });
  spec.components.schemas.MeetupCalculation = object({
    id: uuid, inputVersion: version, attempt: version, optimizationPolicyVersion: { type: "string" },
    calculatedAt: dateTime, expiresAt: dateTime, safeFailureCode: nullableString,
  });
  spec.components.schemas.MeetupResult = {
    ...object({
      status: choices(calculationStatuses), sessionStatus: choices(sessionStatuses),
      inputVersion: version, isPartial: flag,
      intendedParticipantCount: count, includedParticipantCount: count, unavailableParticipantCount: count,
      preferences,
      calculation: { ...spec.components.schemas.MeetupCalculation, nullable: true },
      recommendations: { ...unique(ref("MeetupRecommendation")), maxItems: 10 },
      discovery: object({
        discoveredPlaceCount: { ...count, maximum: 50 },
        status: { ...choices(["MORE_POSSIBLE", "EXHAUSTED", "LIMIT_REACHED"]),
          description: "MORE_POSSIBLE includes a bounded sample with no matches. EXHAUSTED means that the remaining matching pool was checked." },
      }),
    }),
    description: "Recommendations are a single batch. Authorized callers see their own road estimates, which are informational and can be unavailable.",
  };
  const result = ref("MeetupResult");
  spec.paths[path + "/results"] = {
    get: operation("getMeetupResults", "Read the current smart meetup result status and recommendations", bySession, result),
  };
  spec.paths[path + "/calculate"] = {
    post: {
      ...operation("refreshMeetupResults", "Discover up to ten places in the selected governorates", bySession,
        result, object({ after_batch_id: uuid }, [])),
      description: "Omit after_batch_id to start or read the current batch. Supply the latest batch ID to discover more. "
        + "Retrying a cursor returns the same successor while it is current. Up to 50 unique places may be discovered per input version. "
        + "A stale cursor, exhausted pool or completed limit returns 409. Travel estimates do not affect selection or order.",
    },
  };
  spec.paths[path + "/calculations/{calculationId}"] = {
    get: {
      ...operation("getMeetupCalculation", "Revalidate a calculation scoped to this session", ["sessionId", "calculationId"], result),
      description: "Committed discovery batches remain selectable while their search is current and the venues are eligible. "
        + "The result inputVersion is current. Calculation inputVersion identifies the original batch inputs. "
        + "A changed input version omits the prior recommendations and estimates.",
    },
  };
  const searchStatus = choices(searchStatuses);
  const createdAt = { type: "string", format: "date-time" };
  const requestKey = { type: "string", minLength: 1, maxLength: 128, pattern: "^[A-Za-z0-9_.:-]+$" };
  const searchFields = {
    searchId: uuid, sessionId: uuid, status: searchStatus, resultCount: { ...count, maximum: 50 }, preferences,
    inputVersion: { ...version, description: "Current meetup inputs. The batch retains the version used when it was reserved." },
    createdAt, expiresAt: createdAt, batchSize: { ...version, maximum: 10 }, maxResults: { ...version, maximum: 50 },
    latestBatchId: uuid, batch: ref("MeetupDiscoveryBatch"),
  };
  spec.components.schemas.MeetupDiscoveryBatch = object({
    batchId: uuid, sequence: version, inputVersion: version,
    status: searchStatus, stage: choices([...discoveryStages]),
    candidateCount: { ...count, maximum: 10 }, routedCount: { ...count, maximum: 10 },
    placeIds: { ...unique(uuid), maxItems: 10 }, createdAt, finishedAt: dateTime,
  });
  spec.components.schemas.MeetupDiscoveryStatus = object(searchFields);
  spec.components.schemas.MeetupDiscoveryResults = object({
    ...searchFields, recommendations: { ...unique(ref("MeetupRecommendation")), maxItems: 50 },
  });
  const searches = path + "/searches";
  const search = searches + "/{searchId}";
  const bySearch = ["sessionId", "searchId"];
  const discovery = ref("MeetupDiscoveryStatus");
  spec.paths[searches] = { post: {
    ...operation("startMeetupDiscovery", "Start a private incremental search", bySession,
      discovery, object({ idempotency_key: requestKey }), true, 202),
    description: "Uses the selected governorates and catalog preferences. Origins can be outside these governorates. "
      + "Travel time, distance and routing availability do not determine venue eligibility or order. "
      + "Poll for status or join the meetup Socket.IO room for requester-only stages. Retries replay the reserved first batch.",
  } };
  spec.paths[searches + "/current"] = {
    get: operation("currentMeetupDiscovery", "Recover the caller’s latest search after reconnecting", bySession, discovery),
  };
  spec.paths[searches + "/restart"] = { post: {
    ...operation("restartMeetupDiscovery", "Start a fresh search and supersede the caller’s prior search", bySession, discovery,
      object({ idempotency_key: requestKey, preferences: ref("MeetupPreferencesUpdate") }, ["idempotency_key"]), true, 202),
    description: "Uses saved preferences by default. Restart after an input or consent change makes the search stale. A session manager can supply new shared preferences in the same operation.",
  } };
  spec.paths[search] = {
    get: operation("getMeetupDiscoveryStatus", "Read durable search and latest batch status", bySearch, discovery),
  };
  const replay = operation("getMeetupDiscoveryExpansion", "Read the optional road-network replay for the current batch", bySearch,
    object({ networks: { type: "array", maxItems: 6, items: object({
      slot: { ...count, maximum: 5 }, batches: { type: "array", maxItems: 12, items: {
        type: "array", maxItems: 6, items: object({ id: count, coordinates: {
          type: "array", minItems: 2, maxItems: 32,
          items: { type: "array", minItems: 2, maxItems: 2, items: { type: "number" } },
          description: "Road LineString positions in longitude, latitude order.",
        } }),
      } },
    }) } }));
  spec.paths[search + "/expansion"] = { get: {
    ...replay, parameters: [...replay.parameters, { in: "query", name: "batch_id", required: true, schema: uuid }],
    description: "Requester-only. Connected road batches start from authorized coarse inputs. Shared edges reuse an opaque response-local ID. Empty when unavailable or no longer current. Independent of recommendations.",
  } };
  const accumulated = operation("getMeetupDiscoveryResults", "Read committed recommendations in discovery order", bySearch,
    ref("MeetupDiscoveryResults"));
  spec.paths[search + "/results"] = { get: {
    ...accumulated,
    parameters: [...accumulated.parameters, { in: "query", name: "batch_id", schema: uuid,
      description: "Return only this batch's recommendations. Omit to read all committed batches." }],
    description: "Only the caller’s estimates are returned. Venues remain discoverable when travel measurements are unavailable. "
      + "Current searches revalidate catalog availability and refresh estimates after cache expiry. "
      + "A changed input version supersedes the search and clears its recommendations from the response.",
  } };
  spec.paths[search + "/more"] = { post: {
    ...operation("continueMeetupDiscovery", "Append a batch of previously unseen venues", bySearch, discovery,
      object({ idempotency_key: requestKey, after_batch_id: uuid }), true, 202),
    description: "Use the latest terminal batch ID as the cursor. Retrying a key returns the original batch state. A competing request with an outdated cursor returns 409.",
  } };
  spec.paths[search + "/cancel"] = {
    post: operation("cancelMeetupDiscovery", "Cancel the identified batch and preserve committed results", bySearch,
      discovery, object({ batch_id: uuid }), true),
  };
  const effective = object({
    status: choices(["READY", "CONSENT_REQUIRED", "GROUP_EXCLUDED", "STARTING_LOCATION_REQUIRED"]),
    location: { ...object({ latitude: coordinate(90), longitude: coordinate(180),
      name: nullableString, name_ar: nullableString, temporary: flag }), nullable: true },
    transportation: object({ mode, source: choices(["temporary_override", "saved_location", "user_default", "unspecified"]) }),
    override: { ...object({
      location_source: choices(overrideSources), personal_location_id: { ...uuid, nullable: true },
      saved_place_id: { ...uuid, nullable: true }, latitude: { ...latitude, nullable: true },
      longitude: { ...longitude, nullable: true }, transportation_mode: mode,
      expires_at: { type: "string", format: "date-time" },
    }), nullable: true },
    input_version: { type: "integer", minimum: 1 },
    consent_policy_version: { type: "string" },
    routing_consent_policy_version: { type: "string" },
    routing_consent_granted: { type: "boolean" },
  });
  spec.components.schemas.ContextEffectiveStartingLocation = effective;
  const consent = { type: "string", minLength: 1, maxLength: 64 };
  const routingConsent = { ...consent, description: "Send only after explicit consent to use the point in the private routing engine." };
  const temporaryInputs = { consent_policy_version: consent, transportation_mode: mode, routing_consent_policy_version: routingConsent };
  const overrideBody = { oneOf: [
    { ...object({ location_source: choices(["DEFAULT"]), transportation_mode: mode,
      consent_policy_version: consent, routing_consent_policy_version: routingConsent }, ["location_source"]), anyOf: [
      { required: ["transportation_mode"], properties: { transportation_mode: choices(Object.values(transportation_mode)) } },
      { required: ["consent_policy_version"] },
      { required: ["routing_consent_policy_version"] },
    ] },
    object({ location_source: choices(["PERSONAL_LOCATION"]), personal_location_id: uuid, ...temporaryInputs },
      ["location_source", "personal_location_id", "consent_policy_version"]),
    object({ location_source: choices(["SAVED_PLACE"]), saved_place_id: uuid, ...temporaryInputs },
      ["location_source", "saved_place_id", "consent_policy_version"]),
    object({ location_source: choices(["MANUAL_POINT"]), latitude: coordinate(90), longitude: coordinate(180), ...temporaryInputs },
      ["location_source", "latitude", "longitude", "consent_policy_version"]),
  ] };
  for (const [collection, param, context] of [
    ["smart-meetups", "sessionId", "Meetup"], ["outings", "outingId", "Outing"],
  ]) {
    const data = ref("ContextEffectiveStartingLocation");
    spec.paths["/api/" + collection + "/{" + param + "}/my-starting-location"] = {
      get: operation("get" + context + "StartingLocation", "Read your effective starting location and transportation", [param], data),
      put: { ...operation("set" + context + "StartingLocation", "Set your temporary starting location or transportation", [param], data, overrideBody, true),
        description: "For a temporary point or reference, confirm context-only calculation use by sending the current consent policy version from GET. DEFAULT can change transportation without authorizing a point. For an outing, use the current contextual consent policy version to authorize the default starting point. Automatic consent covers Smart Meetup location readiness. Also send the routing consent policy version after the caller explicitly permits use by the private routing engine. Group exclusions remain enforced." },
      delete: operation("clear" + context + "StartingLocation", "Reset to your authorized default inputs", [param], data),
    };
  }
  spec.paths["/api/groups/{groupId}/smart-meetup"] = {
    post: operation("initializeGroupMeetup", "Open planning for all current group members", ["groupId"], groupSession,
      object({ outing_id: uuid }, [])),
  };
  spec.paths["/api/smart-meetups/standalone"] = {
    post: operation("createStandaloneMeetup", "Open or resume your private Quick Meetup", [], standaloneSession, object({})),
  };
  spec.paths[path + "/participants"] = {
    get: operation("listStandaloneParticipants", "List starting points in your active Quick Meetup", bySession, standaloneParticipants),
    post: operation("addManualParticipant", "Add a temporary guest with an approximate starting point", bySession,
      standaloneSession, object(manualFields, ["latitude", "longitude"]), true, 201),
  };
  spec.paths[path + "/participants/{participantId}"] = {
    patch: operation("updateManualParticipant", "Edit a guest in your Quick Meetup. Send both coordinates to move a point.",
      byParticipant, standaloneSession, { ...object(manualFields, []), minProperties: 1 }, true),
    delete: operation("removeManualParticipant", "Remove a guest from your Quick Meetup", byParticipant, standaloneSession),
  };
  spec.paths[path] = {
    get: operation("getMeetupSession", "Read the current session", bySession, session),
    delete: operation("cancelMeetupSession", "Cancel your own planning session", bySession, session),
  };
  spec.paths[path + "/readiness"] = { get: operation("getGroupMeetupReadiness", "Read current participant readiness", bySession, ref("MeetupReadiness")) };
  spec.paths[path + "/refresh"] = { post: operation("refreshMeetupSession", "Revalidate planning inputs", bySession, session) };
  spec.paths["/api/smart-meetups/filter-options"] = {
    get: operation("getMeetupFilterOptions", "List active governorates, catalog categories and supported preference options", [], ref("MeetupFilterOptions")),
  };
  spec.paths[path + "/preferences"] = {
    get: operation("getMeetupPreferences", "Read shared session preferences", bySession, preferences),
    put: operation("updateMeetupPreferences", "Replace preferences for a session you manage. Select at least one active governorate.", bySession, session,
      ref("MeetupPreferencesUpdate"), true),
    patch: { ...operation("updateLegacyMeetupOptimization", "Update the deprecated optimization field for older clients", bySession, session, object({ optimization }), true), deprecated: true },
  };
  spec.paths[path + "/preferences/reset"] = {
    post: operation("resetMeetupPreferences", "Restore catalog filter defaults and retain active governorate selections", bySession, session),
  };
}
