import assert from "node:assert/strict";
import { test } from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { RoutingCacheService } from "../src/services/routing/routing-cache.service.js";
import { getValhallaConfig } from "../src/config/valhalla.js";
import { ValhallaClient } from "../src/services/routing/valhalla-client.js";
import { ValhallaRoutingProvider } from "../src/services/routing/valhalla-routing.provider.js";
import { getRoutePreviewService, configuredRoutingCapabilities } from "../src/services/routing/valhalla-route-preview.service.js";
import type { RouteRequest } from "../src/types/routing/route-preview.js";

const config = getValhallaConfig({ VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: "http://valhalla:8002" })!;
const cairo = { latitude: 30.0444, longitude: 31.2357 };
const giza = { latitude: 30.0259, longitude: 31.2156 };

test("Valhalla remains opt-in, rejects public URLs and validates operational settings", () => {
  assert.equal(getValhallaConfig({}), null);
  assert.equal(config.baseUrl, "http://valhalla:8002");
  for (const url of ["https://public.example.com", "http://valhalla:8002/route", "http://user@valhalla", "http://8.8.8.8"]) {
    assert.throws(() => getValhallaConfig({ VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: url }), /VALHALLA_BASE_URL/);
  }
  assert.throws(() => getValhallaConfig({ VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: config.baseUrl,
    ROUTING_MATRIX_BATCH_SIZE: "2501" }), /ROUTING_MATRIX_BATCH_SIZE/);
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
  await assert.rejects(client.route("auto", cairo, giza), { kind: "limit" });
  await assert.rejects(pending, { kind: "unavailable" });
  await assert.rejects(client.expandRoute("auto", cairo, giza), { kind: "limit" });
  assert.equal(calls, 2);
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
