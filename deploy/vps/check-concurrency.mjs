// Run from the API slot on isolated ARM64 staging. No credentials or user data.
import assert from "node:assert/strict";
import { performance } from "node:perf_hooks";

const cairo = { lat: 30.0432, lon: 31.2385 };
const giza = { lat: 30.0259, lon: 31.2156 };
const alex = { lat: 31.2001, lon: 29.9187 };

async function call(path, payload, validate) {
  const start = performance.now();
  const res = await fetch("http://valhalla:8002/" + path, {
    signal: AbortSignal.timeout(4000),
    ...(payload && {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ costing: "auto", units: "kilometers", ...payload }),
    }),
  });
  assert.equal(res.status, 200);
  validate(await res.json());
  return Math.round(performance.now() - start);
}

const checkStatus = body => assert.match(body.version, /^3\.9\.3(?:$|[-+])/);
const matrix = (source, costing) => call("sources_to_targets", {
  sources: [source], targets: [giza], verbose: false, costing,
}, data => assert.ok(data.sources_to_targets.distances[0][0] > 0));
const route = (source, minKm) => call("route", { locations: [source, giza] },
  data => assert.ok(data.trip.summary.length > minKm));

await call("status", null, checkStatus);
console.log("API runtime", process.platform, process.arch);
for (let round = 1; round <= 3; round++) {
  const cases = {
    cairoMatrix: matrix(cairo, "auto"),
    alexMatrix: matrix(alex, "auto"),
    pedestrian: matrix(alex, "pedestrian"),
    bicycle: matrix(alex, "bicycle"),
    cairoRoute: route(cairo, 0),
    alexRoute: route(alex, 200),
    status: call("status", null, checkStatus),
  };
  const results = await Promise.allSettled(Object.values(cases));
  const durations = Object.fromEntries(Object.keys(cases).map((name, i) => {
    const result = results[i];
    return [name, result.status === "fulfilled" ? result.value : result.reason.name];
  }));
  console.log(JSON.stringify({ round, durationsMs: durations }));
  if (results.some(r => r.status === "rejected")) {
    process.exitCode = 1;
    break;
  }
}
