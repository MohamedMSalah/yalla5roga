import type { Prisma } from "@prisma/client";

/** PostgreSQL delivers this only after the enclosing catalog transaction commits. */
export async function notifyCatalogChanged(tx: Prisma.TransactionClient) {
  await tx.$executeRaw`SELECT pg_notify('places_catalog_changed','changed')`;
}
