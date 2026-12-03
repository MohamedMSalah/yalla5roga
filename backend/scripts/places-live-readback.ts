/** Read-only V2 catalog aggregates. Uses the reviewed runtime target configuration. */
import { prisma } from "../src/config/database.js";
import { catalogSyncRun, syncStatus, verifyPlacesTarget } from "../src/services/places/bulk-sync.js";

try {
  const target = await verifyPlacesTarget();
  const [catalog, states, sources, recentRuns, sync] = await Promise.all([
    prisma.$queryRaw<{discoverable: number}[]>`SELECT COUNT(*)::int AS discoverable FROM discoverable_places`,
    prisma.places.groupBy({ by: ["operational_status", "publication_status", "eligibility_status"], _count: true }),
    prisma.place_sources.groupBy({ by: ["source_id", "source_status"], _count: true }),
    prisma.place_sync_runs.findMany({ take: 5, orderBy: [{created_at:"desc"},{id:"desc"}] }),
    syncStatus(),
  ]);
  console.log(JSON.stringify({
    database: target.database, schema: target.schema, discoverable: catalog[0]?.discoverable ?? 0,
    states, sources, sync, recent_runs: recentRuns.map(catalogSyncRun),
  },null,2));
} finally {
  await prisma.$disconnect();
}
