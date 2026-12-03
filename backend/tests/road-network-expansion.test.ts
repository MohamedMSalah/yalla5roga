import assert from "node:assert/strict";
import { test } from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { connectedRoadReplay, RoadNetworkExpansionService, visualizationOrigins } from "../src/services/routing/road-network-expansion.service.js";
import { ValhallaClient, type ValhallaExpansionEdge } from "../src/services/routing/valhalla-client.js";
import type { RoutingParticipant } from "../src/types/routing/routing-provider.js";

const a: [number, number] = [31.2, 30.04];
const b: [number, number] = [31.201, 30.04];
const c: [number, number] = [31.201, 30.041];
const d: [number, number] = [31.202, 30.04];
const e: [number, number] = [31.199, 30.04];
const root = 0x3fffffffffff;
const point = { latitude: a[1], longitude: a[0] };
const ready = { version: "3.9.3", tileset_last_modified: 1, available_actions: ["expansion"] };
const participant: RoutingParticipant = { id: "caller", scope: "caller", origin: { latitude: 30.04013, longitude: 31.20037 },
  profile: { mode: "WALKING" }, routingAuthorized: true };

function edge(id: number, pred: number, cost: number, ...coordinates: [number, number][]): ValhallaExpansionEdge {
  return { type: "Feature", properties: { edge_id: id, pred_edge_id: pred, cost },
    geometry: { type: "LineString", coordinates } };
}

test("replay restores a connected predecessor order, joins both road directions and keeps branches", () => {
  const shuffled = [edge(4, 1, 9, d, b), edge(8, 10, 1, a, d), edge(5, 2, 7, a, e),
    edge(3, 1, 8, b, c), edge(2, root, 3, b, a), edge(1, root, 2, a, b),
    edge(6, root, 1, [31.2001, 30.0401], [31.2003, 30.0401])];
  assert.deepEqual(connectedRoadReplay(shuffled, point).map(row => row.coordinates), [[a, b], [a, e], [b, c], [b, d]]);
});

test("only explicitly authorized caller and owner-entered visual origins produce coarse engine inputs", () => {
  const guest = { ...participant, id: "guest" };
  const unauthorized = { ...participant, id: "private", routingAuthorized: false };
  const invalid = { ...participant, id: "invalid", origin: { latitude: 91, longitude: 31 } };
  const people = [participant, unauthorized, invalid, guest];
  assert.deepEqual(visualizationOrigins(people, "caller", false), [{ slot: 0, point, profile: participant.profile }]);
  assert.deepEqual(visualizationOrigins(people, "caller", true).map(row => row.slot), [0, 3]);
  assert.deepEqual(visualizationOrigins(people, "observer", false), []);
});

test("display batches share opaque road IDs and use bounded account-scoped cached input", async () => {
  let calls = 0;
  let graph = 1;
  let rotateDuringRequest = false;
  const service = new RoadNetworkExpansionService({ status: async () => ({ ...ready, tileset_last_modified: graph }), expandOrigin: async () => {
    calls++;
    if (rotateDuringRequest) graph++;
    return [edge(987654, root, 10, a, b)];
  } }, 5000);
  const participants = [participant, { ...participant, id: "manual" }];
  const origins = visualizationOrigins(participants, "caller", true);
  const signal = new AbortController().signal;
  const expected = { networks: [0, 1].map(slot => ({ slot, batches: [[{ id: 0, coordinates: [a, b] }]] })) };
  assert.deepEqual(await service.expand("session:caller", origins, signal), expected);
  assert.equal(calls, 1);
  assert.deepEqual(await service.expand("session:caller", origins, signal), expected);
  assert.equal(calls, 1);
  await service.expand("session:different", origins, signal);
  assert.equal(calls, 2);
  graph++;
  assert.deepEqual(await service.expand("session:caller", origins, signal), expected);
  assert.equal(calls, 3);
  rotateDuringRequest = true;
  assert.deepEqual(await service.expand("session:uncached", origins, signal), { networks: [] });
  rotateDuringRequest = false;
  assert.deepEqual(await service.expand("session:uncached", origins, signal), expected);
  const capped = new RoadNetworkExpansionService({
    status: async () => ready, expandOrigin: async () => [edge(1, root, 3, a, b)],
  }, 0, 80);
  assert.deepEqual(await capped.expand("session", origins, signal), { networks: [] });
});

test("an active replay rejects concurrent work and aborts the engine without returning partial geometry", async () => {
  const entered = Promise.withResolvers<void>();
  const stopped = Promise.withResolvers<void>();
  const cancellation = new AbortController();
  let aborted = false;
  const service = new RoadNetworkExpansionService({ status: async () => ready, expandOrigin: async (_point, _profile, signal) => {
    entered.resolve();
    await delay(2000, undefined, { signal }).catch(() => { aborted = signal.aborted; });
    stopped.resolve();
    return [edge(1, root, 10, a, b)];
  } }, 0);
  const origins = visualizationOrigins([participant], "caller", false);
  const request = service.expand("session", origins, cancellation.signal);
  await entered.promise;
  assert.deepEqual(await service.expand("another", origins, new AbortController().signal), { networks: [] });
  cancellation.abort();
  assert.deepEqual(await request, { networks: [] });
  await stopped.promise;
  assert.equal(aborted, true);
});

test("the adapter requests one bounded forward isochrone and validates serialized predecessor IDs", async () => {
  const client = new ValhallaClient({ baseUrl: "http://valhalla-expansion:8002", timeoutMs: 500,
    maxConcurrentRequests: 1, matrixBatchSize: 1, cacheTtlSeconds: 0,
    expansionEnabled: true, expansionMaxEdges: 5, expansionMaxPayloadBytes: 1024,
  }, async (url, init) => {
    assert.equal(url, "http://valhalla-expansion:8002/expansion");
    const request = JSON.parse(String(init?.body));
    assert.equal(request.action, "isochrone");
    assert.equal(request.costing, "pedestrian");
    assert.equal(request.locations.length, 1);
    assert.deepEqual(request.contours, [{ time: 1 }]);
    assert.deepEqual(request.expansion_properties, ["edge_id", "pred_edge_id", "cost"]);
    return Response.json({ type: "FeatureCollection", features: [edge(1, root, 2, a, b)] });
  });
  assert.equal((await client.expandOrigin(point, { mode: "WALKING" }, new AbortController().signal))[0]
    .properties.pred_edge_id, root);
});
