import assert from "node:assert/strict";

const base = "http://127.0.0.1:3000";
const read = (path, init) => fetch(base + path, { signal: AbortSignal.timeout(5000), ...init });
const spec = await read("/api-docs/openapi.json").then(response => {
  assert.equal(response.status, 200);
  return response.json();
});

async function call(path, code) {
  assert.ok(spec.paths[path]?.get?.responses[code], "Missing GET contract for " + path);
  const response = await read(path);
  assert.equal(response.status, code);
  return response;
}

const live = await call("/health/live", 200).then(response => response.json());
const ready = await call("/health/ready", 200).then(response => response.json());
assert.equal(live.status, "live");
assert.equal(ready.status, "ready");
await call("/api/smart-meetups/filter-options", 401);
const payload = await call("/api/routing/capabilities", 200).then(response => response.json());
const car = payload.data.find(option => option.mode === "CAR");
assert.ok(car?.supports_routes && car.supports_matrices);
assert.equal(payload.data.find(option => option.mode === "METRO")?.supports_routes, false);
console.log(JSON.stringify({
  documentedOperations: Object.values(spec.paths).reduce((count, operations) => count + Object.keys(operations).length, 0),
  startup: ready.status,
  anonymousSmartMeetupDenied: true,
  backendValhallaCarRoutes: car.supports_routes,
  backendValhallaCarMatrices: car.supports_matrices,
}));
