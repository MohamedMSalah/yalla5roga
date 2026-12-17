// Short-lived companion to audit-timings.mjs. Run with node --import tsx.
// Uses the normal Express stack and device auth. No workers, sockets or writes.
import { createServer } from "node:http";
import { loadEnvironment } from "../../scripts/environment.mjs";
import { channel } from "node:diagnostics_channel";
import "./audit-timings.mjs";

const check = process.argv.includes("--check");
const allowed = new Set([
  "/", "/api-docs/openapi.json", "/health/live", "/health",
  "/api/groups/cuser", "/api/outings/cuser", "/api/outings/saved", "/api/outings/drafts",
  "/api/notifications", "/api/notifications/sync", "/api/notifications/preferences",
  "/api/invitations", "/api/users/cuser", "/api/users/cuser/locations",
  "/api/users/me/saved-locations", "/api/users/me/transportation-preferences",
  "/api/users/cuser/location-preferences", "/api/users/me/location-privacy",
  "/api/users/me/default-starting-location", "/api/users/cuser/group-location-privacy",
  "/api/places", "/api/places/version", "/api/places/saved", "/api/places/changes",
  "/api/places/geography", "/api/places/categories", "/api/places/vibes",
  "/api/places/licenses", "/api/places/recommendations", "/api/routing/capabilities",
]);

async function run() {
  loadEnvironment("device");
  const url = new URL(process.env.DATABASE_URL);
  url.searchParams.set("options", "-c default_transaction_read_only=on");
  process.env.DATABASE_URL = url.toString();
  process.env.LOG_LEVEL = "silent";
  const { prisma } = await import("../src/config/database.ts");
  const { databaseStage } = await import("../src/monitoring/prisma.ts");
  const { loadDeletedAccounts } = await import("../src/jobs/account-deletion.job.ts");
  const { initFirebase } = await import("../src/config/firebase.ts");
  const { default: app, routeInventory, swaggerCoverage } = await import("../src/app.ts");
  const [mode] = await prisma.$queryRaw`SHOW transaction_read_only`;
  if (mode.transaction_read_only !== "on") throw new Error("read-only");
  await databaseStage.run("schema_and_deleted_accounts", loadDeletedAccounts);
  initFirebase();
  console.log("Read-only verified", swaggerCoverage.documentedApiRoutes);
  if (check) return prisma.$disconnect();
  const server = createServer((req, res) => {
    const path = req.url.split("?")[0];
    if (req.method === "GET" && allowed.has(path)) return app(req, res);
    const endpoint = routeInventory.find(r => r.method === req.method && r.pattern.test(path))?.path;
    channel("yalla.http.timing").publish({
      method: req.method, endpoint: endpoint ?? "unmatched", status: "BLOCKED", source: "guard",
    });
    res.writeHead(503, { "Cache-Control": "no-store", "Content-Type": "application/json" });
    res.end('{"success":false,"message":"Read-only device test"}');
  });
  server.on("error", () => { console.error("Listener unavailable"); process.exit(1); });
  server.listen(Number(process.env.PORT || 3000), process.env.HOST || "0.0.0.0", () => console.log("Reads ready"));
  setTimeout(() => {
    server.close(async () => { await prisma.$disconnect(); process.exit(0); });
    server.closeAllConnections();
  }, 360_000);
}
run().catch(error => {
  console.error(error.message === "read-only" ? "No read-only guarantee" : "Device preflight failed", error.constructor.name);
  process.exit(1);
});
