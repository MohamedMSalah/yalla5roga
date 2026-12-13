import assert from "node:assert/strict";
import { once } from "node:events";
import { readdir } from "node:fs/promises";
import { createServer } from "node:http";
import { test } from "node:test";
import { PrismaClient } from "@prisma/client";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

test("Docker health checks live provider responses and reports pending migrations independently", async t => {
  const directory = new URL("../prisma/migrations/", import.meta.url);
  const names = (await readdir(directory, { withFileTypes: true })).filter(entry => entry.isDirectory())
    .map(entry => entry.name).sort();
  const expectedPending = names.at(-1);
  let rows = names.map(name => ({ migration_name: name, finished: true, rolled_back: false }));
  const databaseUrl = process.env.DATABASE_URL!;
  const client = new PrismaClient({ datasources: { db: { url: databaseUrl } } });
  const database = globalThis as typeof globalThis & { prisma?: PrismaClient };
  database.prisma = new Proxy(client, {
    get(target, property, receiver) {
      if (property === "$queryRaw") return async (query: TemplateStringsArray) =>
        query.join("").includes("_prisma_migrations") ? rows : [{ "?column?": 1 }];
      return Reflect.get(target, property, receiver);
    },
  });
  const [{ default: app }, { recordInfrastructureStartup }] = await Promise.all([
    import("../src/app.js"), import("../src/monitoring/infrastructure-health.js"),
  ]);
  t.after(async () => {
    delete database.prisma;
    process.env.DATABASE_URL = databaseUrl;
    await client.$disconnect();
  });

  let matrixAvailable = true;
  const engine = createServer((req, res) => {
    req.resume();
    const respond = (payload: object) => res.setHeader("Content-Type", "application/json").end(JSON.stringify(payload));
    if (req.url === "/status") return respond({
      version: "3.9.3", tileset_last_modified: 1764320000,
      available_actions: ["route", "sources_to_targets", "isochrone"],
    });
    if (req.url === "/route") return respond({ trip: {
      status: 0, units: "kilometers", summary: { length: 3.781, time: 276.131 },
      legs: [{ shape: "_nwhx@gfnqz@fcc@fgf@" }],
    } });
    if (req.url === "/sources_to_targets" && matrixAvailable) return respond({
      units: "kilometers", sources_to_targets: { distances: [[3.781]], durations: [[276.131]] },
    });
    res.writeHead(404).end();
  });
  engine.listen(0, "127.0.0.1");
  await once(engine, "listening");
  t.after(() => {
    engine.closeAllConnections();
    return new Promise<void>(resolve => { engine.close(() => resolve()); });
  });
  const engineAddress = engine.address();
  assert.ok(engineAddress && typeof engineAddress === "object");
  process.env.VALHALLA_BASE_URL = `http://127.0.0.1:${engineAddress.port}`;
  process.env.VALHALLA_ENABLED = "true";
  delete process.env.YALLA5ROGA_DOCKER_HEALTH;
  process.env.DATABASE_URL = "postgresql://fixture@db.neon.tech/yalla_test";
  t.after(() => {
    delete process.env.YALLA5ROGA_DOCKER_HEALTH;
    delete process.env.VALHALLA_BASE_URL;
    delete process.env.VALHALLA_ENABLED;
  });
  recordInfrastructureStartup(421.3);

  await withApi(app, async base => {
    const path = "/health/infrastructure";
    assert.equal((await fetch(base + path)).status, 404);
    process.env.YALLA5ROGA_DOCKER_HEALTH = "1";
    const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as OpenApi;
    const read = async (httpStatus: number) => {
      const response = await fetch(base + path);
      const body = await response.json();
      assert.equal(response.status, httpStatus, JSON.stringify(body));
      assert.equal(response.headers.get("cache-control"), "no-store");
      responseAssertion(spec, spec.paths[path].get, httpStatus, "application/json", body);
      return body;
    };
    const ready = await read(200);
    assert.equal(ready.startupMs, 421);
    assert.equal(ready.checks.neon.status, "ready");
    assert.equal(ready.checks.egyptGraph.graphVersion, "valhalla:3.9.3:1764320000");
    assert.equal(ready.checks.smartMeetup.matrix, true);

    rows = rows.filter(row => row.migration_name !== expectedPending);
    const unavailable = await read(503);
    assert.deepEqual(unavailable.checks.migrations, { status: "pending", pending: [expectedPending], failed: [], unexpected: [] });
    assert.equal(unavailable.checks.prisma.status, "ready");
    assert.equal(unavailable.checks.backendToValhalla.status, "ready");

    matrixAvailable = false;
    const degradedRouting = await read(503);
    assert.equal(degradedRouting.checks.egyptGraph.status, "ready");
    assert.deepEqual(degradedRouting.checks.smartMeetup, { status: "unavailable", matrix: false });
  });
});
