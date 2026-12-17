// Run from backend with node --import tsx scripts/audit-anonymous.mjs
import { isolatedDatabase } from "../tests/support/isolated-database.ts";
import { withApi, responseAssertion } from "../tests/support/http-fixture.ts";
import { writeFile } from "node:fs/promises";
import assert from "node:assert/strict";

assert.ok(isolatedDatabase && process.env.NODE_ENV === "test", "Disposable yalla_test database required");
process.env.LOG_LEVEL = "info";
process.env.OBS_HTTP_LOG_SAMPLE = "1";
process.env.OBSERVABILITY_ENABLED = "1";
const { default: app, swaggerCoverage } = await import("../src/app.ts");
const { prisma } = await import("../src/config/database.ts");
const lines = [
  "# Anonymous HTTP samples on isolated loopback", "",
  "Each operation received one empty request with synthetic UUIDs. Times include client overhead. DB counts are Prisma calls. Repeat counts distinct operation labels invoked three or more times. A repeated label alone does not establish redundant SQL.", "",
  "Status checks the declared HTTP code. Body checks the returned example against the repository schema assertions where a schema exists. Authenticated success, mutation, cross-account, pagination and complete validation coverage remain NOT TESTED by this sweep.", "",
  "|Method|Path|Declared security|Body defined|HTTP|ms|DB|Repeat|Status|Body|",
  "|---|---|---|---|---|---|---|---|---|---|",
];
const events = new Map();
const original = process.stdout.write;
// Retain only counts from the isolated HTTP reporter. Never persist payloads.
process.stdout.write = chunk => {
  try {
    const e = JSON.parse(String(chunk));
    if (e.event === "http.complete") events.set(e.requestId, [e.dbOperations, e.repeatedDbOperations.length]);
  } catch { /* Ignore non-JSON console messages. */ }
  return true;
};
try {
  await withApi(app, async base => {
    const spec = await (await fetch(base + "/api-docs/openapi.json")).json();
    const resolve = ref => ref.slice(2).split("/").reduce((v,k) => v[k], spec);
    JSON.stringify(spec, (k,v) => {
      if (k === "$ref" && v.startsWith("#/")) assert.ok(resolve(v), "Unresolved OpenAPI reference");
      return v;
    });
    for (const [path, operations] of Object.entries(spec.paths)) {
      for (const [verb, op] of Object.entries(operations)) {
        if (!/^(get|put|post|patch|delete|head|options)$/.test(verb)) continue;
        const method = verb.toUpperCase();
        const t = performance.now();
        const response = await fetch(base + path.replace(/\{[^}]+\}/g, "00000000-0000-4000-8000-000000000001"),
          { method, redirect: "manual", signal: AbortSignal.timeout(15000) });
        const body = await response.text();
        const elapsed = (performance.now() - t).toFixed(2);
        const type = response.headers.get("content-type")?.split(";")[0];
        const declared = op.responses[response.status];
        const doc = declared?.$ref ? resolve(declared.$ref) : declared;
        let schema = "NOT TESTED";
        if (doc?.content) {
          try {
            responseAssertion(spec, op, response.status, type, type === "application/json" ? JSON.parse(body) : body);
            if (doc.content[type]?.schema) schema = "PASS";
          } catch { schema = "FAIL"; }
        }
        const security = (op.security ?? spec.security ?? []).map(rule =>
          Object.keys(rule).join(" + ") || "public").join(" or ") || "public";
        const counts = events.get(response.headers.get("x-request-id")) ?? ["NOT TESTED", "NOT TESTED"];
        lines.push("|" + [method, path, security, op.requestBody ? "yes" : "no", response.status,
          elapsed, ...counts, declared ? "PASS" : "FAIL", schema].join("|") + "|");
      }
    }
  });
} finally {
  process.stdout.write = original;
  await prisma.$disconnect();
}
await writeFile(new URL("../../docs/audit/STARTUP_API_MATRIX.md", import.meta.url), lines.join("\n") + "\n");
console.log(swaggerCoverage, "HTTP samples", lines.length - 8);
if (lines.some(line => line.includes("|FAIL|"))) process.exitCode = 1;
