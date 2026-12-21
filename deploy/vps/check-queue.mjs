// Pipe to node --input-type=module in an isolated backend slot with the real private router.
import assert from "node:assert/strict";
import { getValhallaConfig } from "./dist/config/valhalla.js";
import { ValhallaClient } from "./dist/services/routing/valhalla-client.js";
import { ValhallaRoutingProvider } from "./dist/services/routing/valhalla-routing.provider.js";
import { RoutingHealthService } from "./dist/services/routing/routing-health.service.js";
import { RouteService } from "./dist/services/routing/route.service.js";
import { TravelMatrixService } from "./dist/services/routing/travel-matrix.service.js";
import { ReachableRegionService } from "./dist/services/routing/reachable-region.service.js";
import { metricsText } from "./dist/monitoring/metrics.js";

const config = getValhallaConfig({...process.env, VALHALLA_ENABLED:"true", VALHALLA_BASE_URL:"http://valhalla:8002"});
const calls = {};
const client = new ValhallaClient(config, (url, init) => {
  const action = url.split("/").pop();
  calls[action] = (calls[action] ?? 0) + 1;
  return fetch(url,init);
});
const provider = new ValhallaRoutingProvider(client,100);
const health = new RoutingHealthService(provider);
const cairo = {latitude:30.0444,longitude:31.2357};
const giza = {latitude:30.0259,longitude:31.2156};
const alex = {latitude:31.2001,longitude:29.9187};
const participant = {id:"fixture",scope:"fixture",origin:cairo,profile:{mode:"CAR"},routingAuthorized:true};
const verified = await health.check({});
assert.equal(verified?.graphVersion,"valhalla:3.9.3:1797009142");
for (const width of [1,2,5,10,20,50]) {
  // Fresh application caches per width. The graph stays warm across batches.
  const routes = new RouteService(provider,health,60);
  const matrices = new TravelMatrixService(provider,health,60);
  const regions = new ReachableRegionService(provider,health);
  for (const state of ["cold","repeat"]) {
    for (const key of Object.keys(calls)) calls[key] = 0;
    const start = performance.now();
    const run = async index => {
      const before = performance.now();
      const action = index % 5;
      const signal = AbortSignal.timeout(15000);
      if (action === 0) {
        const [area] = await regions.calculate([participant],3,signal);
        assert.equal(area.status,"REACHABLE");
        assert.ok(area.value.geometries.length);
      } else if (action === 1 || action === 3) {
        const [cell] = await matrices.estimate([participant],[{id:"giza",point:giza}],signal);
        assert.equal(cell.status,"REACHABLE");
        assert.ok(cell.distance_meters > 0);
      } else {
        const route = await routes.preview({ownerId:"fixture",mode:"CAR",origin:action===2?cairo:alex,
          destination:giza,expiresAt:new Date(Date.now()+60000),signal});
        assert.equal(route.status,"AVAILABLE");
        assert.ok(route.distance_meters > (action===2 ? 0 : 200000));
      }
      return performance.now()-before;
    };
    const results = await Promise.allSettled(Array.from({length:width}, (_,i)=>run(i)));
    const times = results.filter(r=>r.status==="fulfilled").map(r=>r.value).sort((a,b)=>a-b);
    const percentile = p => times[Math.ceil(p*times.length)-1] ?? null;
    console.log(JSON.stringify({width,state,success:times.length,elapsed:performance.now()-start,
      median:percentile(.5),p95:percentile(.95),p99:percentile(.99),calls}));
    if (times.length !== width) process.exitCode = 1;
  }
}
console.log(metricsText().split("\n").filter(line=>/^yalla_routing_(wait|execution)_seconds_(count|sum)|^yalla_cache_operations|^yalla_valhalla_queue_|^yalla_routing_queue_depth_(sum|count)/.test(line)).join("\n"));
