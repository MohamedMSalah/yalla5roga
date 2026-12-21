import { isolatedDatabase } from "../tests/support/isolated-database.js";
import { randomBytes, randomInt, randomUUID } from "node:crypto";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { io, type Socket } from "socket.io-client";
import { setTimeout as delay } from "node:timers/promises";
import { performance } from "node:perf_hooks";
import { initializeApp, deleteApp } from "firebase-admin/app";
import { getAuth, type DecodedIdToken } from "firebase-admin/auth";
import { withApi } from "../tests/support/http-fixture.js";
import { cleanupOutingCatalogPlace, seedOutingCatalogPlace, seedOutingGroup } from "../tests/support/outing-v2-fixtures.js";

if (!isolatedDatabase) throw new Error("Set YALLA_TEST_DATABASE_URL to the migrated disposable database");
if (process.env.LOAD_SCENARIO === "authentication") {
  throw new Error("The authentication scenario needs dedicated Firebase test credentials. Use the fixture-auth load scenarios here.");
}

const monitoringToken = randomBytes(32).toString("hex");
process.env.MONITORING_TOKEN = monitoringToken;
process.env.OBS_ISOLATED_LOAD_TEST = "1";
process.env.OBSERVABILITY_ENABLED = "1";
const { default: app } = await import("../src/app.js");
const { prisma } = await import("../src/config/database.js");
const { CreateOutingUseCase } = await import("../src/usecases/outings/create-outing.usecase.js");
const { metricsText, startMetrics, stopMetrics } = await import("../src/monitoring/metrics.js");
const firebase = initializeApp({ projectId: "demo-yalla-local-load" });
const auth = getAuth(firebase);
const capacity = process.env.LOAD_SCENARIO === "connections";
const identities = new Map<string, string>(Array.from({ length: capacity ? 2000 : 10 }, () => [randomUUID(), randomUUID()]));
const ids = [...identities.values()];
auth.verifyIdToken = async (token): Promise<DecodedIdToken> => {
  const uid = identities.get(token);
  if (!uid) throw Object.assign(new Error("Invalid fixture session"), { code: "auth/invalid-id-token" });
  const now = Math.floor(Date.now()/1000);
  return { uid, sub: uid, aud: "demo-yalla-local-load", iss: "https://securetoken.google.com/demo-yalla-local-load",
    auth_time: now, iat: now, exp: now+3600, firebase: { sign_in_provider: "custom", identities: {} },
  };
};

let groupId: string | undefined;
let outingId: string | undefined;
const places: string[] = [];
let anchor: Awaited<ReturnType<typeof seedOutingCatalogPlace>> | undefined;
try {
  await prisma.users.createMany({ data: ids.map((id, index) => ({
    id, name: "Synthetic load account", phone: `+2010${String(index).padStart(4,"0")}${randomInt(1000,9999)}`,
  })) });
  const group = await seedOutingGroup(prisma, "Synthetic load group", ids[0]!, ids.slice(1,10));
  groupId = group.id;
  const outing = await new CreateOutingUseCase().execute({
    title: "Load fixture", group_id: groupId, created_by: ids[0]!,
    scheduled_at: new Date(Date.now() + 14400000), vote_deadline_hours: 2,
    initial_vote_options: [
      { label: "Fixture A", latitude:30.025, longitude:31.23 },
      { label: "Fixture B", latitude:30.028, longitude:31.23 },
    ],
  });
  outingId = outing.id;
  const area = await seedOutingCatalogPlace(prisma, "Fixture Coffee");
  anchor = area;
  const catalog = await prisma.places.createManyAndReturn({
    data: Array.from({ length: 23 }, (_, index) => ({
      name: "Fixture Coffee", normalized_name: `fixture-coffee-${area.id}-${index}`,
      latitude: 30.025 + index/1000, longitude:31.23, area_id:area.area_id, category_id:"cafes",
      operational_status:"open", publication_status:"published", eligibility_status:"eligible",
    })), select: { id: true },
  });
  places.push(...catalog.map(row => row.id));
  const collectCount = () => metricsText().split("\n").find(line => line.startsWith("yalla_db_engine_query_seconds_count{"))
    ?.split(" ").at(-1) ?? "0";

  await withApi(app, async (base, http) => {
    startMetrics();
    const sqlBefore = Number(collectCount());
    const memoryBefore = process.memoryUsage().rss;
    const cpuBefore = process.cpuUsage();
    const started = performance.now();
    if (capacity) {
      const { attachRealtime } = await import("../src/realtime/socket-server.js");
      const server = attachRealtime(http);
      const sockets: Socket[] = [];
      const tokens = [...identities.keys()];
      let drops = 0;
      try {
        for (const target of [100,250,500,1000,2000]) {
          const ramp = performance.now();
          while (sockets.length < target) {
            const batch = tokens.slice(sockets.length, Math.min(target,sockets.length+20));
            await Promise.all(batch.map(async token => {
              const socket = io(base,{ transports:["websocket"],auth:{token},reconnection:false,autoConnect:false });
              sockets.push(socket);
              socket.on("disconnect", () => { drops++; });
              const connected = once(socket,"connect",{signal:AbortSignal.timeout(15000)});
              socket.connect();
              await connected;
            }));
          }
          const rampMs = performance.now()-ramp;
          const times: number[] = [];
          const statuses: Record<string, number> = {};
          const start = performance.now();
          const cpu = process.cpuUsage();
          const paths = ["/places?search=coffee&limit=20","/places/geojson?bbox=31.20,30.01,31.26,30.07&limit=30",
            "/groups/cuser","/outings/cuser","/outings/"+outingId+"/messages?limit=25","/outings/"+outingId+"/messages"];
          for (let round=0; round<12; round++) {
            await Promise.all(tokens.slice(0,10).map(async (token,i) => {
              const index = (i+round)%paths.length;
              const before = performance.now();
              const response = await fetch(base+"/api"+paths[index],{
                headers:{authorization:"Bearer "+token,"content-type":"application/json"},
                ...(index === 5 && {method:"POST",body:JSON.stringify({text:"Synthetic fixture",clientMessageId:randomUUID()})}),
                signal:AbortSignal.timeout(10000),
              });
              await response.arrayBuffer();
              statuses[response.status] = (statuses[response.status] ?? 0)+1;
              times.push(performance.now()-before);
            }));
            await delay(500);
          }
          times.sort((a,b)=>a-b);
          const elapsed = performance.now()-start;
          const usage = process.cpuUsage(cpu);
          const latency = (p:number) => times[Math.ceil(p*times.length)-1];
          console.log(JSON.stringify({target,connected:sockets.filter(s=>s.connected).length,drops,rampMs,
            active:10,elapsed,statuses,rps:times.length*1000/elapsed,median:latency(.5),p95:latency(.95),p99:latency(.99),
            combinedCpuPercent:(usage.user+usage.system)/10/elapsed,rss:process.memoryUsage().rss}));
        }
      } finally {
        for (const socket of sockets) socket.disconnect();
        await server.close();
        stopMetrics();
      }
      return;
    }
    const workload = spawn(process.env.K6_EXECUTABLE ?? "k6", ["run", "monitoring/load/workflows.js"], {
      stdio: "inherit", shell: false,
      env: { ...process.env, API_BASE_URL: base, MONITORING_TOKEN: monitoringToken,
        FIXTURE_TOKENS: [...identities.keys()].join(","), FIXTURE_GROUP: groupId, FIXTURE_OUTING: outingId,
        ALLOW_DISPOSABLE_LOAD: "1" },
    });
    try {
      const [code] = await once(workload, "exit");
      if (code !== 0) process.exitCode = Number(code) || 1;
      const cpu = process.cpuUsage(cpuBefore);
      const wallMs = performance.now() - started;
      console.log(JSON.stringify({
        wallMs: Math.round(wallMs),
        backendCpuMs: (cpu.user + cpu.system) / 1000,
        backendCpuPercentOfOneCore: ((cpu.user + cpu.system) / 10 / wallMs),
        backendRssBeforeMiB: memoryBefore / 1048576,
        backendRssAfterMiB: process.memoryUsage().rss / 1048576,
        sqlStatements: Number(collectCount()) - sqlBefore,
      }, null, 2));
    } finally { stopMetrics(); }
  });
} finally {
  if (outingId) await prisma.outings.deleteMany({ where: { id: outingId } });
  if (groupId) await prisma.groups.deleteMany({ where: { id: groupId } });
  await prisma.places.deleteMany({ where: { id: { in: places } } });
  if (anchor) await cleanupOutingCatalogPlace(prisma,anchor);
  await prisma.users.deleteMany({ where: { id: { in: ids } } });
  await prisma.$disconnect();
  await deleteApp(firebase);
}
