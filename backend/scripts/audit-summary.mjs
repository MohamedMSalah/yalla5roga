// Run from backend. Arguments are independent directory suffixes for
// before, after, anonymous and each passing isolated test series.
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import assert from "node:assert/strict";
const [before, after, anon, ...tests] = process.argv.slice(2);
assert.ok(tests.length && new Set(process.argv.slice(2)).size === process.argv.length - 2);
const docs = new URL("../../docs/audit/", import.meta.url);
const read = id => {
  assert.match(id, /^[a-z0-9_-]{1,40}$/);
  const dir = new URL("../.places-data/timings-" + id + "/", import.meta.url);
  return readdirSync(dir).filter(n => n.endsWith(".jsonl")).flatMap(n =>
    readFileSync(new URL(n, dir), "utf8").trim().split("\n").filter(Boolean).map(line => JSON.parse(line)));
};
const routes = readFileSync(new URL("STARTUP_API_MATRIX.md", docs), "utf8").split("\n")
  .filter(line => /^\|(GET|PUT|POST|DELETE|PATCH|HEAD|OPTIONS)\|/.test(line))
  .map(line => line.split("|").slice(1, 3).join(" "));
const key = r => r.method + " " + r.endpoint.replace(/:(\w+)/g, "{$1}");
const group = (values, fn) => {
  const map = new Map();
  for (const v of values) {
    const k = fn(v);
    if (!map.has(k)) map.set(k, []);
    map.get(k).push(v);
  }
  return map;
};
const sort = a => [...a].sort((x,y) => x-y);
const fmt = n => Number.isFinite(n) ? n.toFixed(2) : "—";
const median = a => {
  const b = sort(a);
  return fmt((b[Math.floor((b.length-1)/2)] + b[Math.floor(b.length/2)]) / 2);
};
const max = a => fmt(Math.max(...a));
const codes = a => [...group(a,r=>r.status)].sort(([x],[y])=>x.localeCompare(y))
  .map(([code, rows]) => code + "×" + rows.length).join(", ") || "—";
const lines = [];
function table(title, columns, rows) {
  lines.push("## " + title, "", "|" + columns.join("|") + "|",
    "|" + columns.map(()=>"---").join("|") + "|",
    ...rows.map(row => "|" + row.join("|") + "|"), "");
}
function collect(events) {
  const db = events.filter(r => r.type === "prisma");
  const requests = events.filter(r => r.type === "http");
  const ids = group(db.filter(r => r.requestId),r => r.requestId);
  for (const r of requests) {
    r.ops = ids.get(r.requestId) ?? [];
    for (const op of r.ops) op.request = r;
  }
  return { db, requests };
}
const first = collect(read(before)), second = collect(read(after));
const anonymous = collect(read(anon));
// A focused rerun supersedes the whole suite. Do not double-count its requests.
const suites = new Map();
const earlier = [];
for (const run of tests) {
  for (const [suite, events] of group(read(run), e => e.suite)) {
    if (suites.has(suite)) earlier.push(...suites.get(suite));
    suites.set(suite, events);
  }
}
const isolated = collect([...suites.values()].flat());
const device = [...first.requests,...second.requests].filter(r=>r.source==="flutter");
const passed = r => /^2\d\d$/.test(r.status);
const success = routes.filter(route => isolated.requests.some(r=>key(r)===route && passed(r)));
assert.equal(new Set(routes).size, routes.length);
for (const k of routes) assert.equal(anonymous.requests.filter(r=>key(r)===k).length, 1, k);
lines.push("# Swagger, Flutter and Prisma observations", "",
  "16 December 2026. Generated from request templates and operation timings. [Interpretation, limitations and reproduction](STARTUP_AND_PERFORMANCE_2026_12.md).",
  "", "The isolated series observed a 2xx response on **" + success.length + " of " + routes.length +
  "** documented operations. The normal server readiness check is reported separately. Every route has an anonymous sample in the [contract matrix](STARTUP_API_MATRIX.md).",
  "", "Isolated HTTP observations total " + isolated.requests.length + " including negative cases and helpers. A targeted rerun replaces the earlier observations of the same test file. The final table retains slow operations from those earlier runs for comparison.",
  "", "Milliseconds are backend wall time. DB totals sum Prisma client operations, which may overlap. No values here represent pure PostgreSQL execution. A dash means no sample. The two A56 observation windows may include foreground returns and automatic retries. They do not count unique button taps.", "");
const summary = rows => rows.length ? [rows.length, codes(rows), median(rows.map(r=>r.durationMs)),
  max(rows.map(r=>r.durationMs)), median(rows.map(r=>r.authMs).filter(Number.isFinite)),
  median(rows.map(r=>r.dbMs)), [...new Set(rows.map(r=>r.dbOperations))].join(", "),
  rows.reduce((n,r)=>n+r.dbSlow,0)] : Array(8).fill("—");
const header = ["Samples","Status × count","Median","Max","Auth median","DB sum median","Calls per request","Slow calls"];
table("Physical Flutter traffic on the guarded server", ["Operation", ...header],
  [...group(device,key)].sort(([a],[b])=>a.localeCompare(b)).map(([k,v])=>[k,...summary(v)]));
table("Read-only guard refusals", ["Template","Requests","Result"],
  [...group([...first.requests,...second.requests].filter(r=>r.source==="guard"),key)]
    .map(([k,v])=>[k,v.length,"BLOCKED"]));
lines.push("The guard rejected non-allowlisted operations before Express. The unmatched GET target was not recorded. The readiness guard rejection was an intentional preflight check. No inference about the original endpoint follows from these refusals.", "");
function publicName(r) {
  if (r.source==="swagger") return key(r) + (r.endpoint.endsWith("changes") ? " · bootstrap" : "");
  if (r.endpoint==="/api/places/changes" && r.source==="internal_reported") return "Completed legacy cursor";
  if (r.endpoint==="/api/places/changes" && r.source==="external") return "Completed compact cursor";
}
const series = [first, second].map(s=>group(s.requests.filter(publicName),publicName));
table("Shared read-only comparisons", ["Workload", "N before / after", "Median before", "Median after",
  "Calls before / after", "Before status", "After status"], [...series[0]].map(([k,a])=>{
    const b=series[1].get(k) ?? [];
    const counts=v=>[...new Set(v.map(r=>r.dbOperations))].join(",");
    return [k,a.length+" / "+b.length,median(a.map(r=>r.durationMs)),median(b.map(r=>r.durationMs)),
      counts(a)+" / "+counts(b),codes(a),codes(b)];
  }));
lines.push("Six OpenAPI repetitions per public route. Eight repetitions per completed-cursor format using the version returned by the server, including the first request. No p95 or p99 claim from these small series. In this run swagger identifies scripted OpenAPI requests, internal_reported labels the legacy delta and external labels the compact delta. These labels describe request metadata only.", "");
const source = e => e.request ? e.request.source + " · " + key(e.request) :
  (e.stage ?? "read-only connection check");
for (const [name, data] of [["Initial",first], ["Repeat",second]]) {
  table(name + " shared Prisma observations", ["Source and route","Prisma operation","N","Median","Max","≥100 ms","≥500 ms","Errors"],
    [...group(data.db,e=>source(e)+"|"+e.operation)].sort(([a],[b])=>a.localeCompare(b)).map(([k,v])=>{
      const t=v.map(e=>e.durationMs);
      return [...k.split("|"),v.length,median(t),max(t),t.filter(n=>n>=100).length,t.filter(n=>n>=500).length,v.filter(e=>e.failed).length];
    }));
}
lines.push("The per-operation table below separates phone observations from the isolated suite. A 2xx means the fixture received a successful HTTP response. It does not verify every response field or actor. HTTP 4xx and 5xx observations include deliberate negative tests. Latencies and call counts in this table cover only the isolated 2xx samples. The anonymous column is a separate run.", "");
const rows = routes.map(k => {
  const all=isolated.requests.filter(r=>key(r)===k);
  const ok=all.filter(passed);
  return [k,codes(anonymous.requests.filter(r=>key(r)===k)),codes(device.filter(r=>key(r)===k)),
    codes(all),median(ok.map(r=>r.durationMs)),max(ok.map(r=>r.durationMs)),
    ok.length ? Math.max(...ok.map(r=>r.dbOperations)) : "—",
    max(ok.map(r=>r.dbMs)),ok.length ? [...new Set(ok.map(r=>r.suite.replace(".test.ts","")))].join(", ") : "NOT TESTED"];
});
table("Per-operation evidence", ["Operation","Anonymous","A56","Isolated status × count",
  "2xx median","2xx max","2xx max calls","2xx max DB sum","2xx fixture"], rows);
const repeated = isolated.requests.filter(r=>passed(r)&&routes.includes(key(r))).flatMap(r=>
  [...group(r.ops,op=>op.operation)].filter(([,a])=>a.length>=3).map(([operation,a])=>({
    k:key(r)+"|"+operation,n:a.length,total:a.reduce((n,e)=>n+e.durationMs,0)
  })));
table("Repeated Prisma labels within successful fixture requests",["Route","Label","Requests","Max calls per request","Max sum ms"],
  [...group(repeated,e=>e.k)].map(([k,a])=>[...k.split("|"),a.length,Math.max(...a.map(e=>e.n)),max(a.map(e=>e.total))])
    .sort((a,b)=>b[3]-a[3]));
lines.push("Repeating an operation label is a review signal only. Different parameter sets, state transitions, authorization checks, and different raw SQL statements can share a label. Query arguments were never captured.", "");
const slow = isolated.db.filter(e=>e.durationMs>=100);
lines.push("Out of " + isolated.db.length + " Prisma operations across isolated test processes, " + slow.length +
  " reached 100 ms. The following table includes setup and teardown. Unscoped work can include test setup, service calls outside Express, and asynchronous work after a response.", "");
function slowTable(title, slow) {
table(title,["Suite","Operation context","Label","N","Median","Max","Errors"],
  [...group(slow,e=>[e.suite.replace(".test.ts",""),e.request?key(e.request):e.stage??"unscoped",e.operation].join("|"))]
    .map(([k,v])=>[...k.split("|"),v.length,median(v.map(e=>e.durationMs)),max(v.map(e=>e.durationMs)),v.filter(e=>e.failed).length])
    .sort((a,b)=>Number(b[5])-Number(a[5])));
}
slowTable("All slow isolated operations grouped by fixture and caller", slow);
if (earlier.length) slowTable("Superseded fixtures before focused reruns", collect(earlier).db.filter(e=>e.durationMs>=100));
writeFileSync(new URL("DEVICE_SWAGGER_PRISMA.md",docs),lines.join("\n").trimEnd()+"\n");
console.log({documented:routes.length,successful:success.length, tests:isolated.requests.length,
  missing: routes.filter(k=>!success.includes(k)), slow:slow.length});
