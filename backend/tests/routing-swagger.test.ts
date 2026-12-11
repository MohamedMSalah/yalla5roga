import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { createServer } from "node:http";
import { once } from "node:events";
import { test } from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import app from "../src/app.js";
import { prisma } from "../src/config/database.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { createFixtureGroups, createFixturePlaces } from "./support/meetups-v2-fixtures.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

const meetupPath = "/api/smart-meetups/{sessionId}";
const matrixPath = meetupPath + "/recommendations/{placeId}/transportation";
const routePath = meetupPath + "/recommendations/{placeId}/my-route";
const startingPath = meetupPath + "/my-starting-location";
const searchesPath = meetupPath + "/searches";
const searchPath = searchesPath + "/{searchId}";
const choices = {
  car: "CAR", car2: "CAR", walking: "WALKING", bicycle: "BICYCLE",
  motorcycle: "MOTORCYCLE", scooter: "MOTOR_SCOOTER", taxi: "TAXI", metro: "METRO", unconsented: "CAR",
} as const;
const costing = { car: "auto", walking: "pedestrian", bicycle: "bicycle", motorcycle: "motorcycle",
  scooter: "motor_scooter", taxi: "taxi" } as const;
const available = Object.keys(costing) as (keyof typeof costing)[];
type Point = { lat: number; lon: number };
const origin = { lat: 30.0444, lon: 31.2357 };
const firstTarget = { lat: 30.0259, lon: 31.2156 };
const secondTarget = { lat: 29.9753, lon: 31.1376 };
const thirdTarget = { lat: 30.03, lon: 31.18 };
const fourthTarget = { lat: 30.02, lon: 31.20 };

test("served Swagger contracts verify private transportation and preserve personal route previews",
  { skip: !isolatedDatabase, timeout: 60_000 }, async t => {
  const live = process.env.YALLA_TEST_VALHALLA_URL;
  if (live) {
    const url = new URL(live);
    assert.equal(url.origin, live);
    assert.equal(url.protocol, "http:");
    assert.equal(url.hostname, "127.0.0.1");
  }
  const matrixCalls: { costing: string; sources: Point[]; targets: Point[] }[] = [];
  let routes = 0;
  let graphEpoch = 1764320000;
  let graphBump = 0;
  let fault: "transient" | "malformed" | "retry" | "unreachable" | "stall" | "long" | null = null;
  let stalls = 0;
  let failureRequests = 0;
  const engine = createServer(async (req, res) => {
    try {
      const body: Buffer[] = [];
      for await (const chunk of req) body.push(chunk);
      const payload = body.length ? JSON.parse(Buffer.concat(body).toString()) : undefined;
      assert.ok(!JSON.stringify(payload ?? {}).includes("route-fixture"));
      res.setHeader("Content-Type", "application/json");
      const respond = (data: unknown, status = 200) => { res.statusCode = status; res.end(JSON.stringify(data)); };
      if (req.url === "/sources_to_targets") {
        assert.equal(payload.verbose, false);
        assert.equal(payload.units, "kilometers");
        assert.equal(payload.locations, undefined);
        assert.equal(payload.shape_format, undefined);
        matrixCalls.push({ costing: payload.costing, sources: payload.sources, targets: payload.targets });
        if (fault === "stall") { stalls++; return; }
        if (fault === "transient" || (fault === "retry" && failureRequests === 0)) {
          failureRequests++;
          return respond({ error_code: 499 }, 503);
        }
        if (fault === "malformed") return respond({ units: "kilometers", sources_to_targets: { distances: [], durations: [] } });
        if (fault === "unreachable") return respond({ units: "kilometers", sources_to_targets: {
          distances: payload.sources.map(() => payload.targets.map(() => null)),
          durations: payload.sources.map(() => payload.targets.map(() => null)),
        } });
        if (fault === "long") return respond({ units: "kilometers", sources_to_targets: {
          distances: payload.sources.map(() => payload.targets.map((_: Point, i: number) => 250 + i * 80)),
          durations: payload.sources.map(() => payload.targets.map((_: Point, i: number) => 50_000 - i * 7000)),
        } });
      }
      if (req.url === "/isochrone") {
        assert.equal(payload.locations.length, 1);
        assert.equal(payload.polygons, true);
        assert.notEqual(payload.costing, "multimodal");
        return respond({ type: "FeatureCollection", features: [{ type: "Feature",
          geometry: { type: "Polygon", coordinates: [[[31.08, 29.9], [31.3, 29.9], [31.3, 30.13],
            [31.08, 30.13], [31.08, 29.9]]] },
          properties: { metric: "time", contour: payload.contours[0].time },
        }] });
      }
      if (req.url === "/route") routes++;
      if (live) {
        const upstream = await fetch(live + req.url, {
          method: req.method, headers: { "Content-Type": "application/json" },
          body: payload ? JSON.stringify(payload) : undefined,
        });
        const response = await upstream.json() as { tileset_last_modified?: number };
        if (req.url === "/status" && response.tileset_last_modified) response.tileset_last_modified += graphBump;
        return respond(response, upstream.status);
      }
      if (req.url === "/status") return respond({ version: "3.9.3", tileset_last_modified: graphEpoch,
        available_actions: ["route", "sources_to_targets", "isochrone"], ...(payload?.verbose && { has_transit_tiles: false }) });
      if (req.url === "/route") return respond({ trip: {
        status: 0, units: "kilometers", summary: { length: 3.781, time: 276.131 },
        legs: [{ shape: "_nwhx@gfnqz@fcc@fgf@" }],
      } });
      const seconds = payload.costing === "pedestrian" ? 3290 : 276;
      const distances = payload.sources.map((source: Point) => payload.targets.map((target: Point) =>
        source.lat === target.lat && source.lon === target.lon ? 0 : 3.781));
      respond({ units: "kilometers", sources_to_targets: {
        distances, durations: distances.map((row: number[]) => row.map(km => km ? seconds : 0)),
      } });
    } catch (error) {
      res.statusCode = 500;
      res.end("{}");
      t.diagnostic(String(error));
    }
  });

  const names = [...Object.keys(choices), "outsider"];
  const ids = Object.fromEntries(names.map(name => [name, "route-fixture-" + randomUUID()]));
  const firebase = initializeApp({ projectId: "demo-yalla-routing" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: string) => {
    assert.ok(ids[token]);
    return { uid: ids[token], firebase: { sign_in_provider: "custom" } };
  });
  const groupId = randomUUID();
  const district = "Routing fixture " + randomUUID();
  const regionCode = `EG-RS-${groupId.slice(0, 8).toUpperCase()}`;
  const venueIds = [randomUUID(), randomUUID(), randomUUID(), randomUUID()].sort();
  engine.listen(0, "127.0.0.1");
  try {
    await once(engine, "listening");
    const addr = engine.address();
    assert.ok(addr && typeof addr !== "string");
    t.mock.property(process, "env", { ...process.env, VALHALLA_ENABLED: "true",
      VALHALLA_BASE_URL: `http://127.0.0.1:${addr.port}`, VALHALLA_TIMEOUT_MS: live ? "4000" : "300" });
    await prisma.users.createMany({ data: names.map((name, i) => ({
      id: ids[name], name, phone: `+201${i % 9}${randomInt(10000000, 99999999)}`,
    })) });
    await createFixtureGroups([{ id: groupId, name: "Routing fixture", owner: ids.car, members:
      Object.keys(choices).filter(name => name !== "car").map(name => ids[name]) }]);
    await prisma.$transaction(tx => createFixturePlaces(tx, [firstTarget, secondTarget, thirdTarget, fourthTarget]
      .map((point, i) => ({ id: venueIds[i], name: "Routing venue " + i, price_level: "budget",
        search_region_id: regionCode, district, category_id: "cafes", latitude: point.lat, longitude: point.lon }))));
    const { areas_ref: { governorate_id: governorateId } } = await prisma.places.findUniqueOrThrow({
      where: { id: venueIds[0] }, select: { areas_ref: { select: { governorate_id: true } } },
    });
    await withApi(app, async base => {
      const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as OpenApi;
      let sessionId = randomUUID();
      let searchId = "";
      let placeId = venueIds[0];
      let query = "";
      async function call(method: string, path: string,
        { token = "car", body, status = 200, extra = "" }: { token?: string; body?: unknown; status?: number; extra?: string } = {}) {
        const suffix = [matrixPath, routePath].includes(path) ? query + extra : "";
        const response = await fetch(base + path.replace("{groupId}", groupId)
          .replace("{sessionId}", sessionId).replace("{searchId}", searchId).replace("{placeId}", placeId) + suffix, {
          method, headers: { ...(token ? { Authorization: "Bearer " + token } : {}),
            ...(body === undefined ? {} : { "Content-Type": "application/json" }) },
          ...(body === undefined ? {} : { body: JSON.stringify(body) }),
        });
        const payload = await response.json();
        assert.equal(response.status, status, JSON.stringify(payload));
        responseAssertion(spec, spec.paths[path][method.toLowerCase()], status, "application/json", payload);
        if ([matrixPath, routePath].includes(path) && response.ok) {
          assert.equal(response.headers.get("cache-control"), "private, no-store");
        }
        return payload.data;
      }
      const capabilities = await call("GET", "/api/routing/capabilities", { token: "" });
      assert.deepEqual(capabilities.filter((row: { supports_matrices: boolean }) => row.supports_matrices)
        .map((row: { mode: string }) => row.mode).sort(), available.map(name => choices[name]).sort());
      assert.deepEqual(capabilities.find((row: { mode: string }) => row.mode === "METRO").unavailability_reason_code,
        "TRANSIT_DATA_UNAVAILABLE");

      const session = await call("POST", "/api/groups/{groupId}/smart-meetup");
      sessionId = session.id;
      const prefs = { ...session.preferences, governorateIds: [governorateId], categoryIds: ["cafes"] };
      await call("PUT", meetupPath + "/preferences", { body: prefs });
      const versions = await call("GET", startingPath);
      const setOrigin = (token: keyof typeof choices, source: Point, allow = true,
        mode: (typeof choices)[keyof typeof choices] = choices[token]) =>
        call("PUT", startingPath, { token, body: {
          location_source: "MANUAL_POINT", latitude: source.lat, longitude: source.lon,
          transportation_mode: mode, consent_policy_version: versions.consent_policy_version,
          ...(allow && { routing_consent_policy_version: versions.routing_consent_policy_version }),
        } });
      for (const name of Object.keys(choices) as (keyof typeof choices)[]) {
        const point = name === "car2" ? { lat: 31.2001, lon: 29.9187 } :
          name === "unconsented" ? { lat: 30.11112, lon: 31.22223 } : origin;
        const allow = name !== "unconsented" && name !== "metro";
        const effective = await setOrigin(name, point, allow);
        assert.equal(effective.routing_consent_granted, allow);
      }
      const refresh = async () => {
        const result = await call("POST", meetupPath + "/calculate");
        assert.deepEqual(result.recommendations.map((row: { placeId: string }) => row.placeId).sort(), venueIds,
          JSON.stringify({ status: result.status, calculation: result.calculation }));
        assert.ok(result.recommendations.every((row: { place: { city: { id: string } } }) => row.place.city.id === regionCode));
        query = `?calculation_id=${result.calculation.id}&input_version=${result.inputVersion}`;
        return result;
      };
      const discovered = await refresh();
      assert.equal(matrixCalls.length, 0);
      assert.equal(routes, 0);
      assert.ok(discovered.recommendations.every(row => !("travelEstimates" in row)));
      await call("GET", matrixPath, { token: "", status: 401 });
      await call("GET", matrixPath, { token: "outsider", status: 403 });
      await call("GET", matrixPath, { extra: "&participant_id=car2", status: 400 });
      const beforeConsent = await call("GET", matrixPath, { token: "unconsented" });
      assert.ok(beforeConsent.options.every(row => row.availability === "CONSENT_REQUIRED"));
      assert.equal(matrixCalls.length, 0);

      const first = await call("GET", matrixPath);
      const road = first.options.filter(row => row.availability === "AVAILABLE");
      assert.ok(road.length > 0);
      assert.equal(road.filter(row => row.isBest).length, 1);
      assert.equal(road[0].isBest, true);
      assert.ok(first.options.filter(row => ["METRO", "PUBLIC_TRANSPORTATION"].includes(row.mode))
        .every(row => row.availability === "UNSUPPORTED" && row.durationSeconds === null));
      assert.ok(matrixCalls.every(call => call.sources.length === 1 && call.sources[0].lat === origin.lat));
      const beforeCache = matrixCalls.length;
      assert.deepEqual(await call("GET", matrixPath), first);
      assert.equal(matrixCalls.length, beforeCache);
      const acrossRegion = await call("GET", matrixPath, { token: "car2" });
      if (live) assert.ok(acrossRegion.options.find(row => row.mode === "CAR")?.distanceMeters > 200_000);
      assert.ok(matrixCalls.some(call => call.sources[0].lat === 31.2001));

      const preview = await call("GET", routePath);
      assert.equal(preview.routing.status, "AVAILABLE");
      assert.equal(preview.routing.geometry.type, "LineString");
      assert.ok(preview.routing.geometry.coordinates.length >= 2);
      if (live) t.diagnostic("Cairo–Giza preview seconds/meters/points " + JSON.stringify(
        [preview.routing.duration_seconds, preview.routing.distance_meters, preview.routing.geometry.coordinates.length]));
      assert.deepEqual(await call("GET", routePath), preview);
      assert.equal((await call("GET", routePath, { token: "unconsented" })).routing.status, "ROUTING_CONSENT_REQUIRED");
      assert.equal(routes, 1);
      await call("GET", routePath, { token: "outsider", status: 403 });
      placeId = randomUUID();
      await call("GET", routePath, { status: 404 });

      placeId = venueIds[0];
      await setOrigin("car", { lat: 30.0432, lon: 31.2385 });
      await call("GET", matrixPath, { status: 409 });
      const afterMove = await refresh();
      await call("GET", matrixPath);
      assert.deepEqual(matrixCalls.at(-1)?.sources, [{ lat: 30.0432, lon: 31.2385 }]);

      if (live) graphBump++;
      else graphEpoch++;
      fault = "transient";
      const unavailable = await call("GET", matrixPath);
      assert.ok(unavailable.options.every(row => !row.isBest && row.durationSeconds === null));
      const before = matrixCalls.length;
      const preserved = await refresh();
      assert.deepEqual(preserved.recommendations.map(row => row.placeId), afterMove.recommendations.map(row => row.placeId));
      assert.equal(matrixCalls.length, before);

      if (live) {
        fault = null;
        graphBump = 0;
        const initialRoutes = routes;
        const started = await call("POST", searchesPath, { status: 202, body: { idempotency_key: randomUUID() } });
        searchId = started.searchId;
        let state = started;
        const deadline = performance.now() + 15_000;
        while (state.status === "RUNNING" && performance.now() < deadline) {
          await delay(200);
          state = await call("GET", searchPath);
        }
        assert.ok(["COMPLETED", "PARTIAL", "EXHAUSTED"].includes(state.status), state.status);
        const [memberA, memberB] = await Promise.all([
          call("GET", searchPath + "/results"),
          call("GET", searchPath + "/results", { token: "car2" }),
        ]);
        assert.equal(memberA.searchId, searchId);
        assert.equal(memberB.searchId, searchId);
        assert.deepEqual(memberA.recommendations, memberB.recommendations);
        assert.equal(memberA.recommendations.length, venueIds.length);
        assert.equal(routes, initialRoutes);
        assert.equal(matrixCalls.length, before);

        const selected = memberA.recommendations[0];
        placeId = selected.placeId;
        query = `?calculation_id=${selected.discoveryBatchId}&input_version=${memberA.inputVersion}`;
        const [optionsA, optionsB, routeA, routeB] = await Promise.all([
          call("GET", matrixPath), call("GET", matrixPath, { token: "car2" }),
          call("GET", routePath), call("GET", routePath, { token: "car2" }),
        ]);
        await call("GET", matrixPath, { extra: "&participant_id=car2", status: 400 });
        await call("GET", routePath, { token: "car2", extra: "&participant_id=car", status: 400 });
        for (const result of [optionsA, optionsB]) {
          assert.deepEqual(Object.keys(result).sort(), ["inputVersion", "options", "placeId"]);
          const options = result.options.filter(row => row.isAvailable);
          assert.ok(options.length > 0);
          assert.equal(options.filter(row => row.isBest).length, 1);
          assert.ok(options[0].isBest);
          const durations = options.map(row => row.durationSeconds);
          assert.deepEqual(durations, [...durations].sort((a, b) => a - b));
        }
        const carA = optionsA.options.find(row => row.mode === "CAR");
        const carB = optionsB.options.find(row => row.mode === "CAR");
        assert.ok(carA?.isAvailable && carB?.isAvailable);
        assert.ok(carA.distanceMeters < 25_000 && carB.distanceMeters > 200_000);
        assert.equal(routeA.routing.status, "AVAILABLE");
        assert.equal(routeB.routing.status, "AVAILABLE");
        assert.deepEqual([routeA.origin.latitude, routeA.origin.longitude], [30.0432, 31.2385]);
        assert.deepEqual([routeB.origin.latitude, routeB.origin.longitude], [31.2001, 29.9187]);
        assert.deepEqual(routeA.destination, routeB.destination);
        assert.notDeepEqual(routeA.routing.geometry, routeB.routing.geometry);
        assert.deepEqual((await call("GET", searchPath + "/results")).recommendations, memberA.recommendations);
        t.diagnostic(`Valhalla graph ${routeA.routing.routing_graph_version}. Both members saw ${memberA.recommendations.length} identically ranked branches. Same-place CAR results (seconds/meters): ${carA.durationSeconds}/${carA.distanceMeters} and ${carB.durationSeconds}/${carB.distanceMeters}.`);
      }
    });
  } finally {
    engine.closeAllConnections();
    if (engine.listening) await new Promise<void>(resolve => engine.close(() => resolve()));
    await prisma.groups.deleteMany({ where: { id: groupId } });
    await prisma.places.deleteMany({ where: { id: { in: venueIds } } });
    await prisma.areas.deleteMany({ where: { normalized_name: district.toLowerCase() } });
    await prisma.governorates.deleteMany({ where: { administrative_code: regionCode } });
    await prisma.users.deleteMany({ where: { id: { in: Object.values(ids) } } });
    await prisma.$disconnect();
    await deleteApp(firebase);
  }
});
