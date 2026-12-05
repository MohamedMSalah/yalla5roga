import { createDirectDatabaseSession } from "../../config/database.js";

let verified: { generation: string; revision: string; digest: string; checkedAt: string; publishedAt?: string } | undefined;

export function recordVerifiedCatalog(generation: string, revision: string, digest: string, publishedAt?: string) {
  verified = { generation, revision, digest, checkedAt: new Date().toISOString(), publishedAt };
}

export function verifiedCatalogPublication() {
  return verified;
}

export async function withCatalogPublicationLock(task: (verifyLock: () => Promise<void>) => Promise<void>) {
  const session = createDirectDatabaseSession("yalla5roga-catalog-publisher");
  let connectionLost = false;
  session.on("error", () => { connectionLost = true; });
  session.on("end", () => { connectionLost = true; });
  try {
    await session.connect();
    const result = await session.query<{ acquired: boolean }>(
      "SELECT pg_try_advisory_lock(hashtextextended('yalla5roga-places-publication', 0)) AS acquired",
    );
    if (!result.rows[0]?.acquired) return false;
    await task(async () => {
      if (connectionLost) throw new Error("Catalog publication lock connection lost");
      await session.query("SELECT 1");
    });
    return true;
  } finally {
    await session.end();
  }
}
