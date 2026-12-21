import assert from "node:assert/strict";
import { test } from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { RoutingCacheService } from "../src/services/routing/routing-cache.service.js";
import { ReachableRegionService } from "../src/services/routing/reachable-region.service.js";
import { RoutingHealthService } from "../src/services/routing/routing-health.service.js";
import { getValhallaConfig, valhallaMaxRoundPositions } from "../src/config/valhalla.js";
import { ValhallaClient } from "../src/services/routing/valhalla-client.js";
import { ValhallaRoutingProvider } from "../src/services/routing/valhalla-routing.provider.js";
import { getRoutePreviewService, configuredRoutingCapabilities } from "../src/services/routing/valhalla-route-preview.service.js";
import type { RouteRequest } from "../src/types/routing/route-preview.js";
import type { RoutingParticipant, RoutingPolygon } from "../src/types/routing/routing-provider.js";

const config = getValhallaConfig({ VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: "http://valhalla:8002" })!;
const cairo = { latitude: 30.0444, longitude: 31.2357 };
const giza = { latitude: 30.0259, longitude: 31.2156 };
const ready = { version: "3.9.3", tileset_last_modified: 11,
  available_actions: ["/route", "/sources_to_targets", "/isochrone"], has_transit_tiles: false };
const outer: [number, number][] = [[31, 30], [32, 30], [32, 31], [31, 31], [31, 30]];
const hole: [number, number][] = [[31.1, 30.1], [31.1, 30.2], [31.2, 30.2], [31.2, 30.1], [31.1, 30.1]];
const polygon: RoutingPolygon = { type: "Polygon", coordinates: [outer, hole] };
const polygonResponse = (contour: number, ...geometries: RoutingPolygon[]) => Response.json({ type: "FeatureCollection",
  features: geometries.map(geometry => ({ type: "Feature", geometry, properties: { contour, metric: "time" } })),
});

test("Valhalla remains opt-in, rejects public URLs and validates operational settings", () => {
  assert.equal(getValhallaConfig({}), null);
  assert.equal(config.baseUrl, "http://valhalla:8002");
  assert.equal(config.isochroneTimeoutMs, 12_000);
  for (const url of ["https://public.example.com", "http://valhalla:8002/route", "http://user@valhalla", "http://8.8.8.8"]) {
    assert.throws(() => getValhallaConfig({ VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: url }), /VALHALLA_BASE_URL/);
  }
  assert.throws(() => getValhallaConfig({ VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: config.baseUrl,
    ROUTING_MATRIX_BATCH_SIZE: "2501" }), /ROUTING_MATRIX_BATCH_SIZE/);
  assert.throws(() => getValhallaConfig({ VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: config.baseUrl,
    VALHALLA_ISOCHRONE_TIMEOUT_MS: "20001" }), /VALHALLA_ISOCHRONE_TIMEOUT_MS/);
});

test("Valhalla road preview decodes polyline6 and preserves journey units", async () => {
  const client = new ValhallaClient(config, async (url, options) => {
    assert.equal(url, "http://valhalla:8002/route");
    assert.equal(options?.method, "POST");
    assert.equal(options?.redirect, "error");
    assert.deepEqual(JSON.parse(String(options?.body)), {
      locations: [{ lat: 30.0444, lon: 31.2357 }, { lat: 30.0259, lon: 31.2156 }],
      costing: "motorcycle", units: "kilometers", directions_type: "none",
    });
    return Response.json({ trip: { status: 0, units: "kilometers", summary: { length: 4.2, time: 437.9 },
      legs: [{ shape: "_nwhx@gfnqz@fcc@fgf@" }] } });
  });
  assert.deepEqual(await client.route("motorcycle", cairo, giza), {
    distance_meters: 4200, duration_seconds: 437.9,
    geometry: { type: "LineString", coordinates: [[31.2357, 30.0444], [31.2156, 30.0259]] },
  });
});

test("matrix batching preserves row and column order and unreachable cells", async () => {
  const pairs: number[] = [];
  const client = new ValhallaClient({ ...config, matrixBatchSize: 4 }, async (url, options) => {
    assert.equal(url, "http://valhalla:8002/sources_to_targets");
    const { sources, targets, verbose } = JSON.parse(String(options?.body)) as {
      sources: { lat: number }[]; targets: { lat: number }[]; verbose: boolean;
    };
    assert.equal(verbose, false);
    pairs.push(sources.length * targets.length);
    return Response.json({ units: "kilometers", sources_to_targets: {
      distances: sources.map(source => targets.map(target => source.lat === target.lat ? null : target.lat / 10)),
      durations: sources.map(source => targets.map(target => source.lat === target.lat ? null : source.lat)),
    } });
  });
  const points = [1, 2, 3].map(latitude => ({ latitude, longitude: 31 }));
  const result = await new ValhallaRoutingProvider(client, 4).matrix({ mode: "WALKING" }, points, points, new AbortController().signal);
  assert.deepEqual(pairs, [4, 2, 3]);
  assert.deepEqual(result, points.map(({ latitude }, row) => points.map((_, col) =>
    row === col ? { status: "UNREACHABLE" } :
      { status: "REACHABLE", value: { distance_meters: (col + 1) * 100, duration_seconds: latitude } })));
});

test("a stalled request releases its slot and oversized expansion fails closed", async () => {
  let calls = 0;
  const client = new ValhallaClient({
    ...config, maxConcurrentRequests: 1, timeoutMs: 100, expansionEnabled: true, expansionMaxPayloadBytes: 1024,
  }, async (_, options) => {
    if (++calls === 1) return new Promise((_, reject) => {
      options?.signal?.addEventListener("abort", () => reject(options.signal?.reason), { once: true });
    });
    return new Response("x".repeat(2048));
  });
  const pending = client.route("auto", cairo, giza);
  await assert.rejects(pending, { kind: "unavailable" });
  await assert.rejects(client.expandRoute("auto", cairo, giza), { kind: "limit" });
  assert.equal(calls, 2);
});

test("isochrones use one origin per request and preserve polygons, holes and disconnected features", async () => {
  const multi: RoutingPolygon = { type: "MultiPolygon", coordinates: [[outer], [outer.map(([lon, lat]) => [lon + 3, lat])]] };
  const costings = new Set<string>();
  const modes = ["CAR", "MOTORCYCLE", "WALKING", "BICYCLE", "MOTOR_SCOOTER", "TAXI"] as const;
  const participants: RoutingParticipant[] = [...modes, ...modes].map((mode, index) => ({ id: `${index}`, scope: `${index}`, profile: { mode },
      origin: { ...cairo, latitude: cairo.latitude + index / 100 }, routingAuthorized: true }));
  let running = 0;
  let peak = 0;
  const client = new ValhallaClient({ ...config, maxConcurrentRequests: 2 }, async (url, init) => {
    if (String(url).endsWith("/status")) return Response.json(ready);
    assert.equal(url, `${config.baseUrl}/isochrone`);
    const body = JSON.parse(String(init?.body));
    costings.add(body.costing);
    assert.equal(body.locations.length, 1);
    assert.equal(body.locations[0].lon, cairo.longitude);
    assert.deepEqual(body.contours, [{ time: 20 }]);
    assert.equal(body.polygons, true);
    assert.equal(body.denoise, 0);
    assert.equal(body.generalize, 0);
    assert.equal(body.show_locations, false);
    peak = Math.max(peak, ++running);
    await delay(5, undefined, { signal: init?.signal ?? undefined });
    running--;
    return polygonResponse(20, polygon, multi);
  });
  const provider = new ValhallaRoutingProvider(client, 100);
  const service = new ReachableRegionService(provider, new RoutingHealthService(provider), 2);
  const results = await service.calculate(participants, 20, new AbortController().signal);
  assert.equal(peak, 1, "one of the two permits stays available to ordinary routing");
  assert.deepEqual([...costings].sort(), ["auto", "bicycle", "motor_scooter", "motorcycle", "pedestrian", "taxi"]);
  assert.equal(results.length, 12);
  for (const result of results) {
    assert.equal(result.status, "REACHABLE");
    assert.deepEqual(result.value.geometries, [polygon, multi]);
  }
});

test("the combined contour limit stops the round before retaining or returning oversized geometry", async t => {
  const client = new ValhallaClient(config, async () => Response.json(ready));
  const provider = new ValhallaRoutingProvider(client, 100);
  const geometry: RoutingPolygon = { type: "Polygon", coordinates: [new Array(valhallaMaxRoundPositions / 2 + 1).fill(outer[0])] };
  const isochrone = t.mock.method(provider, "isochrone", async () => ({ status: "REACHABLE", value: { geometries: [geometry] } }));
  const service = new ReachableRegionService(provider, new RoutingHealthService(provider), 1);
  const participants: RoutingParticipant[] = [0, 1, 2].map(index => ({ id: `${index}`, scope: `${index}`, origin: cairo,
    profile: { mode: "CAR" }, routingAuthorized: true }));
  const result = await service.calculate(participants, 40, new AbortController().signal);
  assert.equal(isochrone.mock.callCount(), 2);
  assert.deepEqual(result, participants.map(() => ({ status: "ROUTING_ERROR", reason: "REACHABLE_GEOMETRY_LIMIT" })));
});

test("reachability blocks Metro and unconsented origins and distinguishes empty and broken contours", async () => {
  const routes: string[] = [];
  const engine = new ValhallaClient(config, async (url, init) => {
    if (String(url).endsWith("/status")) return Response.json(ready);
    const { costing } = JSON.parse(String(init?.body));
    routes.push(costing);
    return costing === "pedestrian" ? polygonResponse(25) : polygonResponse(10, polygon);
  });
  const provider = new ValhallaRoutingProvider(engine, 100);
  const service = new ReachableRegionService(provider, new RoutingHealthService(provider));
  const point: RoutingParticipant = { id: "owner", scope: "owner", origin: cairo, profile: { mode: "CAR" }, routingAuthorized: true };
  const results = await service.calculate([
    { ...point, routingAuthorized: false }, { ...point, profile: { mode: "METRO" } },
    { ...point, profile: { mode: "WALKING" } }, { ...point, profile: { mode: "MOTORCYCLE" } },
  ], 25, new AbortController().signal);
  assert.deepEqual(results.map(result => result.status), ["ROUTING_CONSENT_REQUIRED",
    "UNSUPPORTED_TRANSPORTATION", "REACHABLE", "ROUTING_ERROR"]);
  assert.deepEqual(results[2], { status: "REACHABLE", value: { geometries: [], graphVersion: "valhalla:3.9.3:11" } });
  assert.deepEqual(routes.sort(), ["motorcycle", "pedestrian"]);
});

test("an aborted queued request never reaches Valhalla and a temporary error can retry", async () => {
  const firstStarted = Promise.withResolvers<void>();
  const firstRelease = Promise.withResolvers<void>();
  let calls = 0;
  const client = new ValhallaClient({ ...config, maxConcurrentRequests: 1 }, async () => {
    if (++calls === 1) {
      firstStarted.resolve();
      await firstRelease.promise;
      return Response.json(ready);
    }
    return calls === 2 ? new Response(null, { status: 503 }) : Response.json(ready);
  });
  const active = client.status(new AbortController().signal);
  await firstStarted.promise;
  const waiting = new AbortController();
  const queued = client.status(waiting.signal);
  waiting.abort();
  await assert.rejects(queued, { name: "AbortError" });
  assert.equal(calls, 1);
  firstRelease.resolve();
  await active;
  await client.status(new AbortController().signal);
  assert.equal(calls, 3);
});

test("partial matrices retain valid entries and distinguish missing values from zero and unreachable pairs", async () => {
  const provider = new ValhallaRoutingProvider(new ValhallaClient(config, async () =>
    Response.json({ units: "kilometers", sources_to_targets: {
      distances: [[0, null, 1.3, 2.1]], durations: [[0, null, null]],
    } })), 100);
  const matrix = await provider.matrix({ mode: "CAR" }, [cairo], [cairo, giza, cairo, giza], new AbortController().signal);
  assert.deepEqual(matrix, [[{ status: "REACHABLE", value: { distance_meters: 0, duration_seconds: 0 } },
    { status: "UNREACHABLE" }, { status: "ROUTING_ERROR", reason: "INCOMPLETE_MATRIX_CELL" },
    { status: "ROUTING_ERROR", reason: "INCOMPLETE_MATRIX_CELL" }]]);
});

test("configured previews reuse unchanged inputs per owner and graph and preserve typed fallbacks", async t => {
  t.mock.property(process, "env", { VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: config.baseUrl });
  let graph = 11;
  let routeCalls = 0;
  let routeFailure = false;
  const fetcher = t.mock.method(globalThis, "fetch", async (url: string) => {
    if (url.endsWith("/status")) return Response.json({ version: "3.9.3", tileset_last_modified: graph,
      available_actions: ["route", "sources_to_targets"], has_transit_tiles: false });
    routeCalls++;
    if (routeFailure) return Response.json({ error_code: 442 }, { status: 400 });
    return Response.json({ trip: { status: 0, units: "kilometers", summary: { length: 4.2, time: 437.9 },
      legs: [{ shape: "_nwhx@gfnqz@fcc@fgf@" }] } });
  });
  const service = getRoutePreviewService();
  const point = (location: typeof cairo) => ({ ...location, name: "private name", name_ar: null });
  const request: RouteRequest = {
    ownerId: "owner-a", context: { kind: "outing", id: "outing-a" }, input_version: 1,
    mode: "CAR", origin: point(cairo), destination: point(giza), expiresAt: new Date(Date.now() + 10_000),
  };
  const stored = await service.preview(request);
  assert.equal(stored.status, "AVAILABLE");
  assert.deepEqual(await service.preview(request), stored);
  assert.equal(routeCalls, 1);
  await service.preview({ ...request, ownerId: "owner-b" });
  await service.preview({ ...request, input_version: 2 });
  assert.equal(routeCalls, 2);
  assert.equal(JSON.stringify(fetcher.mock.calls[1].arguments).includes("private name"), false);
  assert.deepEqual((await configuredRoutingCapabilities()).filter(row => row.supports_matrices).map(row => row.mode),
    ["CAR", "MOTORCYCLE", "WALKING", "BICYCLE", "MOTOR_SCOOTER", "TAXI"]);
  assert.equal((await service.preview({ ...request, mode: "METRO" })).status, "MODE_UNSUPPORTED");
  graph++;
  routeFailure = true;
  assert.equal((await service.preview({ ...request, input_version: 3 })).status, "NO_ROUTE");
});

test("shared cache deduplicates overlapping work, isolates cancellation and expires entries", async () => {
  const cache = new RoutingCacheService<number>(25, 8, () => true);
  const caller = new AbortController();
  let shared: AbortSignal | undefined;
  let resolveFirst!: (result: Map<string, number>) => void;
  const first = cache.resolve(["a", "b"], (_, signal) => {
    shared = signal;
    return new Promise(resolve => { resolveFirst = resolve; });
  }, caller.signal);
  const second = cache.resolve(["b", "c"], async keys => {
    assert.deepEqual(keys, ["c"]);
    return new Map([["c", 3]]);
  });
  await Promise.resolve();
  caller.abort();
  await assert.rejects(first, { name: "AbortError" });
  assert.equal(shared?.aborted, false);
  resolveFirst(new Map([["a", 1], ["b", 2]]));
  assert.deepEqual(await second, new Map([["b", 2], ["c", 3]]));
  assert.equal((await cache.resolve(["b"], async () => assert.fail("cache miss"))).get("b"), 2);
  await delay(35);
  assert.equal((await cache.resolve(["b"], async () => new Map([["b", 4]]))).get("b"), 4);

  const onlyWaiter = new AbortController();
  let stopped = false;
  const pending = cache.resolve(["d"], async (_, signal) => new Promise((_, reject) => {
    signal.addEventListener("abort", () => { stopped = true; reject(signal.reason); }, { once: true });
  }), onlyWaiter.signal);
  await Promise.resolve();
  onlyWaiter.abort();
  await assert.rejects(pending, { name: "AbortError" });
  assert.equal(stopped, true);
});

test("a batch-wide graph error is isolated before assigning pair reachability", async () => {
  const provider = new ValhallaRoutingProvider(new ValhallaClient(config, async (_, options) => {
    const { sources, targets } = JSON.parse(String(options?.body));
    if (sources.length > 1 || sources[0].lat === giza.latitude) {
      return Response.json({ error_code: 170 }, { status: 400 });
    }
    return Response.json({ units: "kilometers", sources_to_targets: {
      distances: sources.map(() => targets.map(() => 3.781)), durations: sources.map(() => targets.map(() => 276)),
    } });
  }), 100);
  const signal = new AbortController().signal;
  assert.deepEqual(await provider.matrix({ mode: "CAR" }, [cairo, giza], [cairo], signal), [
    [{ status: "REACHABLE", value: { distance_meters: 3781, duration_seconds: 276 } }],
    [{ status: "UNREACHABLE" }],
  ]);
});

test("Metro previews reject bus-only or walk-only responses even when transit tiles exist", async () => {
  let type = "bus";
  const provider = new ValhallaRoutingProvider(new ValhallaClient(config, async (_, options) => {
    const payload = JSON.parse(String(options?.body));
    assert.equal(payload.costing, "multimodal");
    assert.deepEqual(payload.date_time, { type: 0 });
    return Response.json({ trip: {
      status: 0, units: "kilometers", summary: { length: 4.2, time: 437.9 },
      legs: [{ shape: "_nwhx@gfnqz@fcc@fgf@", maneuvers: [{ travel_mode: "transit", travel_type: type }] }],
    } });
  }), 100);
  const signal = new AbortController().signal;
  assert.deepEqual(await provider.route({ mode: "METRO" }, cairo, giza, signal),
    { status: "UNSUPPORTED_TRANSPORTATION", reason: "NO_TRANSIT_ITINERARY" });
  type = "metro";
  assert.equal((await provider.route({ mode: "METRO" }, cairo, giza, signal)).status, "REACHABLE");
});

test("private Valhalla sidecar serves Cairo and Giza polygons and multimode matrices",
  { skip: !process.env.YALLA_TEST_VALHALLA_URL, timeout: 60_000 }, async () => {
    const live = getValhallaConfig({ VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: process.env.YALLA_TEST_VALHALLA_URL,
      VALHALLA_TIMEOUT_MS: "18000", VALHALLA_MAX_CONCURRENT_REQUESTS: "2" })!;
    const provider = new ValhallaRoutingProvider(new ValhallaClient(live), live.matrixBatchSize);
    const health = new RoutingHealthService(provider);
    const service = new ReachableRegionService(provider, health);
    const signal = AbortSignal.timeout(55_000);
    const graph = await health.check({ transit: true, signal });
    assert.ok(graph?.supportsRoutes && graph.supportsMatrices && graph.supportsIsochrones);
    const modes = ["CAR", "MOTORCYCLE", "WALKING", "BICYCLE", "MOTOR_SCOOTER", "TAXI"] as const;
    const participants: RoutingParticipant[] = modes.map((mode, index) => ({ id: `probe-${index}`, scope: "live-test",
      origin: index % 2 ? giza : cairo, profile: { mode }, routingAuthorized: true }));
    const regions = await service.calculate(participants, 15, signal);
    for (const [i, row] of regions.entries()) {
      const participant = participants[i];
      assert.equal(row.status, "REACHABLE", `Isochrone outcome for ${participant.profile!.mode}`);
      assert.ok(row.value.geometries.length > 0);
      assert.equal(row.value.graphVersion, graph.graphVersion);
      const [[destination]] = await provider.matrix(participant.profile!, [participant.origin!],
        [participant.origin === giza ? cairo : giza], signal);
      assert.equal(destination.status, "REACHABLE", `Matrix outcome for ${participant.profile!.mode}`);
      assert.ok(destination.value.duration_seconds > 0 && destination.value.distance_meters > 0);
    }
    assert.equal(provider.matrixRestriction({ mode: "METRO" }), "TRANSIT_MATRIX_UNSUPPORTED");
  });
