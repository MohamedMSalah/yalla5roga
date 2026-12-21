import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import express from "express";
import { swaggerSpec } from "../src/config/swagger.js";
import { createAuthMiddleware } from "../src/middleware/auth.middleware.js";
import { errorMiddleware } from "../src/middleware/error.middleware.js";
import { MeetupCalculationRepository } from "../src/repositories/meetups/meetup-calculation.repository.js";
import { MeetupPreferencesRepository } from "../src/repositories/meetups/meetup-preferences.repository.js";
import { MeetupRecommendationRepository } from "../src/repositories/meetups/meetup-recommendation.repository.js";
import { MeetupSessionRepository } from "../src/repositories/meetups/meetup-session.repository.js";
import { MeetupSpatialRepository } from "../src/repositories/meetups/meetup-spatial.repository.js";
import { createMeetupRoutes } from "../src/routes/meetups/meetup.routes.js";
import { MeetupCandidateFilterService } from "../src/services/meetups/meetup-candidate-filter.service.js";
import { MeetupEventPublisher } from "../src/services/meetups/meetup-event-publisher.js";
import { ValhallaClient, ValhallaError } from "../src/services/routing/valhalla-client.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import type { MeetupResult } from "../src/types/meetups/meetup-result.js";
import type { MeetupSession } from "../src/types/meetups/meetup-session.js";
import { GetMeetupResultsUseCase } from "../src/usecases/meetups/meetup-result.usecases.js";
import { MeetupSessionWorkflow } from "../src/usecases/meetups/meetup-session.usecases.js";
import { GetEffectiveStartingLocationUseCase } from "../src/usecases/users/starting-location-override.usecases.js";
import { ForbiddenError, UnauthorizedError } from "../src/utils/errors.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

const sessionPath = "/api/smart-meetups/{sessionId}";
const transportationPath = sessionPath + "/recommendations/{placeId}/transportation";

function fixtureApp() {
  const app = express();
  app.use(express.json());
  app.get("/api-docs/openapi.json", (_req, res) => { res.json(swaggerSpec); });
  app.use(createMeetupRoutes(createAuthMiddleware(async uid => {
    if (!["member-a", "member-b", "outsider"].includes(uid)) throw new UnauthorizedError();
    return { uid };
  })));
  app.use(errorMiddleware);
  return app;
}

test("served OpenAPI verifies geographic expansion and caller-only lazy transportation", async t => {
  const previousEnabled = process.env.VALHALLA_ENABLED;
  const previousUrl = process.env.VALHALLA_BASE_URL;
  process.env.VALHALLA_ENABLED = "true";
  process.env.VALHALLA_BASE_URL = "http://127.0.0.1:18653";
  t.after(() => {
    if (previousEnabled === undefined) delete process.env.VALHALLA_ENABLED;
    else process.env.VALHALLA_ENABLED = previousEnabled;
    if (previousUrl === undefined) delete process.env.VALHALLA_BASE_URL;
    else process.env.VALHALLA_BASE_URL = previousUrl;
  });

  const origin = ({ latitude: 30, longitude: 31.25 });
  const otherOrigin = ({ latitude: 30, longitude: 31.31 });
  const points = new Map([["member-a", origin], ["member-b", otherOrigin]]);
  const participants = [...points].map(([id, point]) => ({ id, origin: point, locationAuthorized: true }));
  const sessionId = randomUUID();
  const calculationId = randomUUID();
  const expiresAt = new Date(Date.now() + 60_000);
  const session = { id: sessionId, input_fingerprint: "fixture", input_version: 2, expires_at: expiresAt,
    status: "active" } as MeetupSession;
  const preferences = defaultMeetupPreferences();
  const candidates = [
    { placeId: randomUUID(), point: { latitude: 30, longitude: 31.252 }, distancesMeters: [200, 8200] },
    { placeId: randomUUID(), point: { latitude: 30, longitude: 31.275 }, distancesMeters: [4400, 4400] },
  ].map(({ distancesMeters, ...candidate }) => ({ distancesMeters, candidate: { ...candidate, categoryId: "cafes",
    budgetLevel: "UNKNOWN" as const, comparablePrice: null, averageRating: null, bayesianRating: null } }));
  const [nearOne, shared] = candidates;
  let readiness = "QUEUED" as MeetupResult["status"];
  let recommendations: MeetupResult["recommendations"] = [];
  let consent = true;
  let authorizationRevision = randomUUID();
  let transitTiles = true;
  let graphVersion = 1;
  const radii: number[] = [];
  const visited = new Set<string>();
  const tx = {
    catalog_state: { findUniqueOrThrow: async () => ({ generation_id: "fixture", revision: 1n }) },
    $queryRaw: async () => consent ? [{ allowed: true, revision: authorizationRevision }] : [],
    meetup_calculations: { update: async ({ data }: { data: { status: string } }) => {
      readiness = data.status.toUpperCase() as MeetupResult["status"];
    } },
  };
  t.mock.method(MeetupSessionWorkflow.prototype, "withSession", async function (uid, id, run) {
    assert.equal(id, sessionId);
    if (!points.has(uid)) throw new ForbiddenError("Current group membership required");
    return run(tx, session);
  });
  t.mock.method(GetEffectiveStartingLocationUseCase.prototype, "read", async (_tx, uid) => ({
    effective: { input_version: session.input_version, location: points.get(uid), override: null },
    routingAuthorized: consent, expiresAt,
  }));
  t.mock.method(GetMeetupResultsUseCase.prototype, "read", async (_tx, _session, _uid, options) => {
    options?.captureLocationParticipants?.(participants);
    return {
      status: readiness, sessionStatus: "ACTIVE", inputVersion: session.input_version, preferences,
      intendedParticipantCount: participants.length, includedParticipantCount: participants.length,
      unavailableParticipantCount: 0, isPartial: false, sharedGeometry: null,
      discovery: { discoveredPlaceCount: visited.size, status: "MORE_POSSIBLE" },
      calculation: readiness === "QUEUED" ? null : {
        id: calculationId, inputVersion: session.input_version, attempt: 1, optimizationPolicyVersion: "5",
        expiresAt, calculatedAt: new Date(0), safeFailureCode: null,
      },
      recommendations,
    } satisfies MeetupResult;
  });
  t.mock.method(MeetupSessionRepository.prototype, "get", async () => session);
  t.mock.method(MeetupSessionRepository.prototype, "spatialSearch", async (_signal, run) => run(tx));
  t.mock.method(MeetupPreferencesRepository.prototype, "validateGeography", async () => ({}));
  t.mock.method(MeetupPreferencesRepository.prototype, "validateCategories", async () => {});
  t.mock.method(MeetupSpatialRepository.prototype, "coveringRadius", async (_tx, origins) => {
    assert.deepEqual(origins, [origin, otherOrigin]);
    return 4400;
  });
  t.mock.method(MeetupCandidateFilterService.prototype, "withinSharedArea", async (_tx, _preferences, area) => {
    radii.push(area.radiusMeters);
    return { candidates: candidates.filter(row => Math.max(...row.distancesMeters) <= area.radiusMeters),
      limited: false, geometry: null };
  });
  t.mock.method(MeetupCandidateFilterService.prototype, "findCatalogCandidates", async (_tx, ids) =>
    candidates.filter(row => ids.includes(row.candidate.placeId)).map(row => row.candidate));
  t.mock.method(MeetupRecommendationRepository.prototype, "discovered", async () => [...visited]);
  t.mock.method(MeetupRecommendationRepository.prototype, "lockCatalogPlaces", async () => {});
  t.mock.method(MeetupCalculationRepository.prototype, "nextAttempt", async () => 1);
  t.mock.method(MeetupCalculationRepository.prototype, "create", async () => ({ id: calculationId }));
  t.mock.method(MeetupEventPublisher.prototype, "enqueue", async () => {});
  t.mock.method(MeetupRecommendationRepository.prototype, "create", async (_tx, _calc, rows) => {
    recommendations = rows.map(({ placeId, publishedPoint }, index) => {
      visited.add(placeId);
      return {
        placeId, rank: index + 1, discoveryBatchId: calculationId, averageRating: null, ratingCount: 0, budgetLevel: "UNKNOWN",
        explanationCodes: [], place: { id: placeId, branch_id: placeId, brand_id: null, brand_name: null, branch_name: null,
          branch_count: 0, name: "Fixture", name_ar: null, name_en: null, area: "Fixture", address: null, category_id: "cafes",
          vibe: "food", status: "active", vibes: [], ...publishedPoint, price_level: null, cover_image_url: "", source: "manual",
          area_id: randomUUID(), governorate_id: randomUUID(), country_id: randomUUID(),
          city: { id: "EG-C", name_en: "Cairo", name_ar: "القاهرة" } },
      };
    });
    return [];
  });
  const statusCalls = t.mock.method(ValhallaClient.prototype, "status", async (_signal, verbose) => ({
    version: "3.9.3", tileset_last_modified: graphVersion, available_actions: ["route", "sources_to_targets"],
    ...(verbose && { has_transit_tiles: transitTiles }),
  }));
  let failMotorcycle = true;
  let onMatrix: (() => void) | undefined;
  const matrix = t.mock.method(ValhallaClient.prototype, "matrixBatch", async (costing, from, to) => {
    onMatrix?.();
    if (costing === "motorcycle" && failMotorcycle) throw new ValhallaError("unavailable");
    return from.map(origin => to.map(destination => {
      const delta = Math.round(Math.abs(origin.longitude - destination.longitude) * 10000);
      const duration = costing === "pedestrian" ? delta * 4 :
        costing === "bicycle" && origin.longitude === otherOrigin.longitude ? Math.round(delta / 2) : delta;
      return { duration_seconds: duration + 10, distance_meters: delta * 10 };
    }));
  });
  const transit = t.mock.method(ValhallaClient.prototype, "transitJourney", async mode => {
    if (mode === "METRO") throw new ValhallaError("no_transit");
    return { duration_seconds: 800, distance_meters: 1600 };
  });

  await withApi(fixtureApp(), async url => {
    const spec = await fetch(url + "/api-docs/openapi.json").then(res => res.json()) as OpenApi;
    const call = async (path: string, { method = "GET", uid = "member-a", expected = 200,
      placeId = shared.candidate.placeId, version = session.input_version, body, extra = "" }:
      { method?: "GET" | "POST"; uid?: string; expected?: number; placeId?: string; version?: number;
        body?: object; extra?: string } = {}) => {
      const operation = spec.paths[path][method.toLowerCase()];
      const route = path.replace("{sessionId}", sessionId).replace("{placeId}", placeId);
      const query = path === transportationPath ? "?calculation_id=" + calculationId + "&input_version=" + version + extra : "";
      const res = await fetch(url + route + query, { method,
        headers: { ...(uid && { authorization: "Bearer " + uid }), ...(body && { "content-type": "application/json" }) },
        ...(body && { body: JSON.stringify(body) }) });
      const json = await res.json();
      assert.equal(res.status, expected, JSON.stringify(json));
      responseAssertion(spec, operation, res.status, "application/json", json);
      if (res.ok) assert.equal(res.headers.get("Cache-Control"), "private, no-store");
      return json.data;
    };

    assert.equal(spec.paths[sessionPath + "/searches/{searchId}/expansion"], undefined);
    await call(sessionPath + "/searches", { method: "POST", expected: 400,
      body: { idempotency_key: "invalid-mode", transportation_mode: "CAR" } });
    await call(sessionPath + "/calculate", { method: "POST", expected: 400, body: { mode: "CAR" } });
    const search = await call(sessionPath + "/calculate", { method: "POST", body: {} });
    assert.deepEqual(search.recommendations.map(row => row.placeId), [shared.candidate.placeId, nearOne.candidate.placeId]);
    assert.deepEqual(radii, [5900, 8400, 12400, 20400, 36400, 68400]);
    const memberResult = await call(sessionPath + "/results", { uid: "member-b" });
    assert.deepEqual(memberResult.recommendations, search.recommendations);
    assert.equal(statusCalls.mock.callCount(), 0);
    assert.ok(!JSON.stringify(search).includes("transportation"));

    await call(transportationPath, { uid: "", expected: 401 });
    await call(transportationPath, { uid: "outsider", expected: 403 });
    await call(transportationPath, { extra: "&participant_id=member-b", expected: 400 });
    await call(transportationPath, { placeId: randomUUID(), expected: 404 });
    await call(transportationPath, { version: 1, expected: 409 });
    assert.equal(matrix.mock.callCount(), 0);

    const [first, duplicate] = await Promise.all([call(transportationPath), call(transportationPath)]);
    assert.deepEqual(duplicate, first);
    assert.equal(matrix.mock.callCount(), 4);
    assert.ok(first.options.every(row => Object.keys(row).sort().join(",") ===
      "availability,distanceMeters,durationSeconds,isAvailable,isBest,mode"));
    assert.ok(first.options.every(row => row.isAvailable === (row.availability === "AVAILABLE")));
    const available = first.options.filter(row => row.isAvailable);
    assert.equal(first.options.length, 6);
    assert.equal(available.filter(row => row.isBest).length, 1);
    assert.ok(available[0].isBest);
    assert.deepEqual(available.map(row => row.durationSeconds), available.map(row => row.durationSeconds).sort((a, b) => a - b));
    assert.ok(first.options.some(row => row.mode === "METRO" && row.availability === "NO_ROUTE"));
    assert.ok(first.options.some(row => row.mode === "MOTORCYCLE" && row.availability === "TEMPORARILY_UNAVAILABLE"));
    assert.ok(first.options.filter(row => row.availability !== "AVAILABLE").every(row =>
      !row.isBest && row.durationSeconds === null && row.distanceMeters === null));
    assert.deepEqual(Object.keys(first).sort(), ["inputVersion", "options", "placeId"]);
    assert.equal(transit.mock.callCount(), 2);
    const successes = () => matrix.mock.calls.filter(call => call.arguments[0] !== "motorcycle").length;
    failMotorcycle = false;
    const cachedCount = successes();
    const cached = await call(transportationPath);
    assert.equal(successes(), cachedCount);
    assert.equal(transit.mock.calls.filter(call => call.arguments[0] === "PUBLIC_TRANSPORTATION").length, 1);
    assert.equal(transit.mock.calls.filter(call => call.arguments[0] === "METRO").length, 1);
    assert.ok(cached.options.some(row => row.mode === "MOTORCYCLE" && row.availability === "AVAILABLE"));

    const [otherMember, otherDestination] = await Promise.all([
      call(transportationPath, { uid: "member-b" }),
      call(transportationPath, { placeId: nearOne.candidate.placeId }),
    ]);
    assert.notDeepEqual(otherMember.options, cached.options);
    assert.equal(cached.options.find(row => row.isBest)?.mode, "CAR");
    assert.equal(otherMember.options.find(row => row.isBest)?.mode, "BICYCLE");
    assert.notDeepEqual(otherDestination.options, cached.options);
    authorizationRevision = randomUUID();
    const beforeNewAuthorization = matrix.mock.callCount();
    await call(transportationPath);
    assert.equal(matrix.mock.callCount(), beforeNewAuthorization + 4);
    points.set("member-a", { ...origin, longitude: 31.26 });
    session.input_version++;
    await call(transportationPath, { version: 2, expected: 409 });
    assert.notDeepEqual((await call(transportationPath)).options, cached.options);
    graphVersion++;
    transitTiles = false;
    const roadOnly = await call(transportationPath);
    assert.ok(roadOnly.options.filter(row => ["METRO", "PUBLIC_TRANSPORTATION"].includes(row.mode)).every(row =>
      row.availability === "UNSUPPORTED" && row.durationSeconds === null && row.distanceMeters === null));
    onMatrix = () => { consent = false; };
    graphVersion++;
    await call(transportationPath, { expected: 409 });
    onMatrix = undefined;
    const calls = matrix.mock.callCount();
    const noConsent = await call(transportationPath);
    assert.ok(noConsent.options.every(row => row.availability === "CONSENT_REQUIRED" && !row.isBest));
    assert.equal(matrix.mock.callCount(), calls);
    const after = await call(sessionPath + "/results");
    assert.deepEqual(after.recommendations, search.recommendations);
  });
});
