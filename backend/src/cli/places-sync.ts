import { egyptGovernorates } from "../config/egypt-governorates.js";
import { runCatalogSchedule } from "../services/places/sync-schedule.js";
import { parsePlacesSyncArgs, primarySources } from "./places-sync-options.js";
import { loadCatalogEnvironment } from "./places-environment.js";

const help = `places:sync [options]

Scope: --governorate=SLUG | --governorates=SLUG,... | --all-governorates
       --city=cairo|giza|alexandria (legacy). Default: Cairo, Giza, Alexandria.
Source: --source=osm|overture|all | --sources=osm,overture. Default: overture.
Enrichment: --enrich=overpass,wikidata --photos
Execution: --dry-run [--limit=N] --mode=incremental|full --batch-size=N
           --sync (incremental) | --initial (full)
Artifacts: --reuse | --manifest=FILE | --manifest=osm:FILE,overture:FILE
Recovery: --resume=RUN_ID (one source and its original artifact)
Worker: --schedule --interval-seconds=N (requires PLACES_SCHEDULER_ENABLED=true)
Discovery: --help | --list-governorates | --list-sources | --status [--source=SOURCE]`;

async function main() {
  const options = parsePlacesSyncArgs(process.argv.slice(2));
  if (options.action === "help") { console.log(help); return; }
  if (options.action === "list-governorates") { console.log(JSON.stringify(egyptGovernorates, null, 2)); return; }
  if (options.action === "list-sources") {
    console.log(JSON.stringify({ primary: primarySources, supplementary: ["overpass", "wikidata"], image_discovery: ["wikimedia-commons"] }, null, 2));
    return;
  }
  await loadCatalogEnvironment();
  const [{ prisma }, { synchronizePlaceSources, syncStatus, verifyPlacesTarget }] = await Promise.all([
    import("../config/database.js"), import("../services/places/places-sync.js"),
  ]);
  const stop = new AbortController();
  const interrupt = () => stop.abort();
  process.once("SIGINT", interrupt);
  process.once("SIGTERM", interrupt);
  try {
    if (options.action === "status") {
      await verifyPlacesTarget();
      const statuses = await Promise.all(options.sources.map(syncStatus));
      console.log(JSON.stringify(statuses.length === 1 ? statuses[0] : statuses, null, 2));
      return;
    }
    const run = async () => {
      const report = await synchronizePlaceSources({ ...options, signal: stop.signal });
      console.log(JSON.stringify(report, null, 2));
      return report.complete || (report.failures.length === 0 && options.limit !== undefined);
    };
    if (options.action !== "schedule") {
      if (!await run()) process.exitCode = 1;
      return;
    }
    if (process.env.PLACES_SCHEDULER_ENABLED !== "true") throw new Error("The places scheduler is disabled");
    const target = await verifyPlacesTarget();
    if (!target.loopback && (process.env.NODE_ENV !== "production" || process.env.PLACES_ENVIRONMENT !== "production" ||
        process.env.PLACES_HOSTED_SCHEDULE_APPROVED !== "true")) throw new Error("Hosted schedule requires release approval");
    const seconds = options.intervalSeconds ?? Number(process.env.PLACES_SYNC_INTERVAL_SECONDS || 86400);
    await runCatalogSchedule({ signal: stop.signal, seconds, run,
      report: error => console.error(error instanceof Error ? error.message : "Scheduled catalog sync failed") });
  } finally {
    process.off("SIGINT", interrupt);
    process.off("SIGTERM", interrupt);
    await prisma.$disconnect();
  }
}

try { await main(); }
catch (error) {
  console.error(error instanceof Error ? error.message : "Catalog sync failed");
  process.exitCode = 1;
}
