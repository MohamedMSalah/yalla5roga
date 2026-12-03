import { Prisma } from "@prisma/client";
import { ValidationError } from "../../utils/errors.js";
/** Invoked in the outing mutation transaction; historical reads are unaffected. */
export async function assertSelectablePlaces(
  tx: Prisma.TransactionClient,
  ids: (string | null | undefined)[],
) {
  const selected = [...new Set(ids.filter((id): id is string => !!id))];
  if (!selected.length) return;
  const rows = await tx.$queryRaw<{ id: string }[]>`
    SELECT p.id FROM places p JOIN discoverable_places d ON d.id=p.id
    WHERE p.id IN (${Prisma.join(selected.map((id) => Prisma.sql`${id}::uuid`))})
      AND d.operational_status IN ('open','unknown') FOR SHARE OF p`;
  if (rows.length !== selected.length)
    throw new ValidationError("A selected place is unavailable");
}
