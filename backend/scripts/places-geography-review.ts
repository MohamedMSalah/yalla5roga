import { parseArgs } from "node:util";
import { prisma } from "../src/config/database.js";
import { verifyPlacesTarget, withLease } from "../src/services/places/bulk-sync.js";
import { notifyCatalogChanged } from "../src/services/places/catalog-notifications.js";
import { readReviewedGeography, reviewGeography } from "../src/services/places/reviewed-geography.js";

async function main() {
  const { values } = parseArgs({ options: {
    bundle: { type: "string" }, "approved-sha256": { type: "string" },
    apply: { type: "boolean" }, help: { type: "boolean" },
  } });
  if (values.help) {
    console.log("places-geography-review.ts --bundle=<review.json> [--apply --approved-sha256=<digest>]");
    console.log("Preview a reviewed geography dossier with read-only PostGIS checks. Apply inserts approved reference rows.");
    return;
  }
  if (!values.bundle || Boolean(values.apply) !== Boolean(values["approved-sha256"])) {
    throw new Error("Provide --bundle. Applying requires both --apply and --approved-sha256.");
  }
  const bundle = await readReviewedGeography(values.bundle, values["approved-sha256"]);
  await verifyPlacesTarget();
  const apply = values.apply === true;
  const report = await withLease(!apply, undefined, (token, check) =>
    prisma.$transaction(async tx => {
      check();
      if (apply) {
        const [lease] = await tx.$queryRaw<Array<{ valid: boolean }>>`
          SELECT token=${token}::uuid AND expires_at>clock_timestamp() AS valid
          FROM place_sync_locks WHERE lock_key='catalog' FOR UPDATE`;
        if (!lease?.valid) throw new Error("Catalog geography lease was lost");
      } else {
        await tx.$executeRaw`SET TRANSACTION READ ONLY`;
      }
      const result = await reviewGeography(tx, bundle, apply);
      const created = [...result.governorates, ...result.areas].some(row => row.operation === "create");
      if (result.applied && created) await notifyCatalogChanged(tx);
      return result;
    }, { isolationLevel: "RepeatableRead", timeout: 120_000 }));
  console.log(JSON.stringify(report, null, 2));
  if (apply && !report.applied) process.exitCode = 1;
}

main().catch(error => {
  console.error(error instanceof Error ? error.message : String(error));
  process.exitCode = 1;
}).finally(() => prisma.$disconnect());
