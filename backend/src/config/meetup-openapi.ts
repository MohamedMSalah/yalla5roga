import { transportation_mode } from "@prisma/client";
import { catalogExplanationCodes } from "../types/meetups/meetup-result.js";
import { travelEstimateStatuses } from "../types/routing/routing-provider.js";
import { discoveryStages } from "../types/meetups/meetup-discovery.js";
import { meetupOptimizations } from "../types/meetups/meetup-session.js";
import {
  defaultMeetupPreferences, minimumRatings, OptimizationPriority,
  searchRegionIdPattern, selectableBudgetLevels,
} from "../types/meetups/meetup-preferences.js";
import { meetupFilterSelectionLimit } from "../validators/meetups/meetup-preferences.validator.js";
import { meetupSearchCommandsPerMinute } from "../middleware/meetup-search-rate-limit.middleware.js";
import { roadExpansionBounds } from "../services/routing/road-network-expansion.service.js";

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
  const optimization = choices(meetupOptimizations);
  spec.components.schemas.MeetupReadiness = readiness;
  const unique = (items: Schema) => ({ type: "array", items, uniqueItems: true });
  const filterValues = (items: Schema) => ({ ...unique(items), maxItems: meetupFilterSelectionLimit });
  const ratings = { type: "number", enum: minimumRatings };
  const budgets = choices(selectableBudgetLevels);
  const priorities = choices(Object.values(OptimizationPriority));
  const categoryId = { type: "string", minLength: 1, maxLength: 64 };
  const cityId = { type: "string", pattern: searchRegionIdPattern.source,
    description: "Legacy ISO 3166-2 governorate code from filter options, e.g. EG-C or EG-GZ." };
  const areaIds = { ...filterValues(uuid),
    description: "Optional verified administrative area IDs, fixed for this search. Empty accepts all areas in the selected geography." };
  const preferences = ref("MeetupPreferences");
  spec.components.schemas.MeetupPreferences = {
    ...object({
      countryId: { ...uuid, description: "Country from the active filter options." },
      governorateIds: { ...filterValues(uuid), description: "Verified governorate UUIDs. Empty accepts all governorates in scope." },
      cityIds: { ...filterValues(cityId), deprecated: true },
      categoryIds: filterValues(categoryId),
      budgetLevels: filterValues(budgets),
      minimumRating: { ...ratings, nullable: true, enum: [...minimumRatings, null] },
      additionalPriorities: filterValues(priorities),
      plannedMeetupAt: { type: "string", format: "date-time", nullable: true },
      requireOpenAtMeetupTime: flag,
      optimization,
    }, ["cityIds", "categoryIds", "budgetLevels", "minimumRating", "additionalPriorities", "plannedMeetupAt", "requireOpenAtMeetupTime"]),
    example: defaultMeetupPreferences(),
  };
  spec.components.schemas.MeetupPreferencesUpdate = {
    ...spec.components.schemas.MeetupPreferences,
    required: [],
    example: { optimization: "BALANCED" },
  };
  const categoryName = { type: "string" };
  spec.components.schemas.MeetupFilterOptions = object({
    categories: unique(object({ id: categoryId, name_ar: categoryName, name_en: categoryName })),
    countries: unique(object({ id: uuid, iso2: { type: "string", pattern: "^[A-Z]{2}$" }, name_ar: categoryName, name_en: categoryName })),
    governorates: unique(object({ id: uuid, country_id: uuid, administrative_code: { type: "string", nullable: true },
      name_ar: categoryName, name_en: categoryName })),
    areas: unique(object({ id: uuid, governorate_id: uuid, name_ar: categoryName, name_en: categoryName })),
    cities: { ...unique(object({ id: cityId, name_ar: categoryName, name_en: categoryName })), deprecated: true },
    optimizations: unique(optimization),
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
    const responses: Record<string, Schema> = { [status]: { description: "Current private state",
      headers: { "Cache-Control": { schema: { type: "string", example: "private, no-store" } } }, content: {
      "application/json": { schema: object({ success: flag, data }) },
    } } };
    for (const [code, name] of Object.entries({ 400: "BadRequest", 401: "Unauthorized", 403: "Forbidden",
      404: "NotFound", 409: "Conflict", 429: "TooManyRequests", 500: "InternalServerError" })) responses[code] = { $ref: "#/components/responses/" + name };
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
  const position = { type: "array", minItems: 2, maxItems: 2, items: coordinate(180),
    description: "WGS84 [longitude, latitude], with latitude in [-90, 90]." };
  const ring = { type: "array", minItems: 4, items: position, description: "Closed linear ring." };
  const polygonRings = { type: "array", minItems: 1, items: ring,
    description: "Exterior ring followed by interior rings that define holes." };
  spec.components.schemas.MeetupReachableGeometry = {
    oneOf: [
      object({ type: choices(["Polygon"]), coordinates: polygonRings }),
      object({ type: choices(["MultiPolygon"]), coordinates: { type: "array", minItems: 1, items: polygonRings } }),
    ],
    description: "Valid GeoJSON reachable geometry in WGS84. Polygon holes and disconnected parts are retained.",
  };
  const reachableGeometry = ref("MeetupReachableGeometry");
  const optionalGeometry = {
    oneOf: [reachableGeometry, { type: "object", nullable: true, enum: [null] }],
    description: "Null when there is no common coverage or a participant's privacy settings prevent display.",
  };
  spec.components.schemas.MeetupReachableContour = object({
    step: version, contourMinutes: version, sharedGeometry: optionalGeometry,
    participantRegions: { type: "array", items: object({
      participantId: { type: "string", description: "Requester or owner-entered guest identifier." },
      geometry: reachableGeometry,
    }) },
  });
  spec.components.schemas.MeetupPlaceSummary = object({
    id: uuid, branch_id: uuid, brand_id: { ...uuid, nullable: true }, brand_name: nullableString,
    branch_name: nullableString, branch_count: count, name: { type: "string" }, name_ar: nullableString,
    name_en: nullableString, area: { type: "string" }, address: nullableString, category_id: nullableString,
    vibe: { type: "string" }, vibes: unique({ type: "string" }), status: choices(["active"]),
    latitude, longitude, price_level: nullableString, cover_image_url: { type: "string" }, source: { type: "string" },
    area_id: uuid, governorate_id: uuid, country_id: uuid,
    city: { ...object({ id: { type: "string", description: "Governorate code if assigned, otherwise its UUID." },
      name_ar: categoryName, name_en: categoryName }), deprecated: true },
  });
  const measurement = { type: "number", minimum: 0, nullable: true };
  const knownMeasurement = { type: "number", minimum: 0 };
  spec.components.schemas.MeetupRoutingMetrics = object({
    participantCount: version, averageTravelTimeSeconds: knownMeasurement, maximumTravelTimeSeconds: knownMeasurement,
    totalTravelTimeSeconds: knownMeasurement, averageTravelDistanceMeters: knownMeasurement,
    maximumTravelDistanceMeters: knownMeasurement, totalTravelDistanceMeters: knownMeasurement,
    travelTimeSpreadSeconds: knownMeasurement, travelTimeStdDevSeconds: knownMeasurement,
    fairnessScore: { ...knownMeasurement, maximum: 1 },
    bayesianRating: { type: "number", minimum: 1, maximum: 5, nullable: true },
    matchScore: { ...knownMeasurement, maximum: 1 },
  });
  spec.components.schemas.MeetupRecommendation = object({
    placeId: uuid, place: ref("MeetupPlaceSummary"), rank,
    averageRating: { type: "number", minimum: 1, maximum: 5, nullable: true }, ratingCount: count,
    budgetLevel: choices([...selectableBudgetLevels, "UNKNOWN"]),
    explanationCodes: unique(choices([...catalogExplanationCodes])),
    discoveryBatchId: uuid,
    travelEstimates: { ...unique(ref("MeetupTravelEstimate")), maxItems: 1, description: "Caller-only estimate." },
    myTravelTimeSeconds: measurement, myRoadDistanceMeters: measurement,
    estimateStatus: choices([...travelEstimateStatuses]),
    routingMetrics: { ...ref("MeetupRoutingMetrics"),
      description: "Only supplied when the requester may see every contributing participant’s metrics." },
  }, ["placeId", "place", "rank", "averageRating", "ratingCount", "budgetLevel", "explanationCodes",
    "discoveryBatchId", "travelEstimates", "myTravelTimeSeconds", "myRoadDistanceMeters", "estimateStatus"]);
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
      sharedGeometry: optionalGeometry,
      discovery: object({
        discoveredPlaceCount: { ...count, maximum: 50 },
        status: { ...choices(["MORE_POSSIBLE", "EXHAUSTED", "LIMIT_REACHED"]),
          description: "MORE_POSSIBLE includes a bounded sample with no matches. EXHAUSTED means that the remaining matching pool was checked." },
      }),
    }, ["status", "sessionStatus", "inputVersion", "isPartial", "intendedParticipantCount", "includedParticipantCount",
      "unavailableParticipantCount", "preferences", "calculation", "recommendations", "discovery"]),
    description: "Recommendations are a single ranked batch. Authorized callers receive their own travel estimates.",
  };
  const result = ref("MeetupResult");
  spec.paths[path + "/results"] = {
    get: operation("getMeetupResults", "Read the current smart meetup result status and recommendations", bySession, result),
  };
  const calculate = operation("refreshMeetupResults", "Discover a batch of reachable places or read the current batch", bySession,
    result, object({ after_batch_id: uuid }, []));
  calculate.responses["504"] = {
    description: "The calculation exceeded its operational deadline.",
    content: { "application/json": { schema: ref("ErrorResponse"),
      example: { success: false, message: "Smart Meetup calculation exceeded its deadline", code: "DEADLINE_EXCEEDED" } } },
  };
  spec.paths[path + "/calculate"] = {
    post: {
      ...calculate,
      description: "Omit after_batch_id to start or read the current batch. Supply the latest batch ID to discover more. "
        + "Retrying a cursor returns the same successor while it is current. Up to 50 unique places may be discovered per input version. "
        + "A stale cursor, exhausted pool or completed limit returns 409. The account search command limit is "
        + meetupSearchCommandsPerMinute + " per minute.",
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
    latestBatchId: uuid, batch: ref("MeetupDiscoveryBatch"), areaIds,
  };
  const progressFields = { batchId: uuid, inputVersion: version,
    stage: choices(discoveryStages), candidateCount: count, routedCount: count };
  spec.components.schemas.MeetupDiscoveryProgress = {
    ...object({ sessionId: uuid, searchId: uuid, ...progressFields }),
    description: "Requester-only Socket.IO payload for smart_meetup:<stage> after an authorized meetup:join.",
  };
  spec.components.schemas.MeetupDiscoveryBatch = object({
    ...progressFields, sequence: version, status: choices([...searchStatuses, "QUEUED"]),
    placeIds: { ...unique(uuid), maxItems: 10 }, createdAt, finishedAt: dateTime, failureCode: nullableString,
  }, ["batchId", "sequence", "inputVersion", "status", "stage", "candidateCount", "routedCount",
    "placeIds", "createdAt", "finishedAt"]);
  const searchRequired = Object.keys(searchFields);
  spec.components.schemas.MeetupDiscoveryStatus = object(searchFields, searchRequired);
  spec.components.schemas.MeetupDiscoveryResults = object({
    ...searchFields, recommendations: { ...unique(ref("MeetupRecommendation")), maxItems: 50 },
    sharedGeometry: optionalGeometry, routingParticipantCount: count, excludedParticipantCount: count,
  }, [...searchRequired, "recommendations"]);
  const searches = path + "/searches";
  const search = searches + "/{searchId}";
  const bySearch = ["sessionId", "searchId"];
  const discovery = ref("MeetupDiscoveryStatus");
  spec.paths[searches] = { post: {
    ...operation("startMeetupDiscovery", "Start a private incremental search", bySession,
      discovery, object({ idempotency_key: requestKey, area_ids: areaIds }, ["idempotency_key"]), true, 202),
    "x-socket-io": { join: "meetup:join", event: "smart_meetup:<stage>", payload: ref("MeetupDiscoveryProgress") },
    description: "Builds common reachability from authorized participant isochrones, then applies area, governorate and catalog filters to venues. "
      + "Actual road-network cost determines ranking. Poll for status or join the meetup Socket.IO room for requester-only stages. "
      + "Retries replay the reserved first batch. Start, restart, more and calculate share an account limit of "
      + meetupSearchCommandsPerMinute + " commands per minute.",
  } };
  spec.paths[searches + "/current"] = {
    get: operation("currentMeetupDiscovery", "Recover the caller’s latest search after reconnecting", bySession, discovery),
  };
  spec.paths[searches + "/restart"] = { post: {
    ...operation("restartMeetupDiscovery", "Start a fresh search and supersede the caller’s prior search", bySession, discovery,
      object({ idempotency_key: requestKey, preferences: ref("MeetupPreferencesUpdate"), area_ids: areaIds }, ["idempotency_key"]), true, 202),
    description: "Uses saved preferences by default. An input or consent change supersedes the existing search. A session manager can supply new shared preferences in the same operation.",
  } };
  spec.paths[search] = {
    get: operation("getMeetupDiscoveryStatus", "Read durable search and latest batch status", bySearch, discovery),
  };
  const roadEdge = object({
    id: { ...count, description: "Opaque edge ID local to this response." },
    coordinates: { type: "array", minItems: 2, maxItems: roadExpansionBounds.pointsPerEdge, items: position },
  });
  const roadNetwork = object({
    slot: { ...count, maximum: roadExpansionBounds.origins - 1,
      description: "Slot 0 is the requester. Quick Meetup slots 1–5 follow the owner's guest list order; unavailable guests are omitted." },
    batches: { type: "array", minItems: 1,
      maxItems: Math.ceil(roadExpansionBounds.edgesPerOrigin / roadExpansionBounds.edgesPerBatch),
      items: { type: "array", minItems: 1, maxItems: roadExpansionBounds.edgesPerBatch, items: roadEdge } },
  });
  const replay = operation("getMeetupDiscoveryExpansion", "Read reachable contours and optional bounded road edges", bySearch,
    object({
      networks: { type: "array", maxItems: roadExpansionBounds.origins, items: roadNetwork,
        description: "Optional real graph-edge replay. Empty unless requested, authorized, and available from the separate configured engine." },
      contours: { type: "array", items: ref("MeetupReachableContour") },
    }));
  spec.paths[search + "/expansion"] = { get: {
    ...replay, parameters: [...replay.parameters, { in: "query", name: "batch_id", required: true, schema: uuid },
      { in: "query", name: "include_networks", schema: { ...flag, default: false },
        description: "Request optional graph-edge playback for this batch." }],
    description: "Requester-only progressive Valhalla isochrones. The caller receives their own contours and, for Quick Meetup, "
      + "contours for owner-entered guests. The shared region is withheld unless all contributing contours can be shown to this caller. "
      + "Optional road replay uses only coarse routing-authorized requester or owner-entered guest origins on a separate private service. "
      + "Empty contours mean unavailable or no longer current. Retrieve selected full route lines through the personal route preview endpoint.",
  } };
  const accumulated = operation("getMeetupDiscoveryResults", "Read committed recommendations in discovery order", bySearch,
    ref("MeetupDiscoveryResults"));
  spec.paths[search + "/results"] = { get: {
    ...accumulated,
    parameters: [...accumulated.parameters, { in: "query", name: "batch_id", schema: uuid,
      description: "Return only this batch's recommendations. Omit to read all committed batches." }],
    description: "Only the caller’s estimates are returned. New recommendations require confirmed reachability for all included participants. "
      + "Current searches revalidate catalog eligibility. "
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
    get: operation("getMeetupFilterOptions", "List countries, governorates, administrative areas, categories and optimization options", [], ref("MeetupFilterOptions")),
  };
  spec.paths[path + "/preferences"] = {
    get: operation("getMeetupPreferences", "Read shared session preferences", bySession, preferences),
    put: operation("updateMeetupPreferences", "Replace preferences for a session you manage", bySession, session,
      ref("MeetupPreferencesUpdate"), true),
    patch: { ...operation("updateLegacyMeetupOptimization", "Update the session optimization strategy for older clients", bySession, session, object({ optimization }), true), deprecated: true },
  };
  spec.paths[path + "/preferences/reset"] = {
    post: operation("resetMeetupPreferences", "Restore Balanced and catalog filter defaults and keep the geographic selections", bySession, session),
  };
}
