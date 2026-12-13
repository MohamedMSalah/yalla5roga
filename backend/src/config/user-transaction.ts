import type { Prisma, PrismaClient } from "@prisma/client";

/// Pass only the verified account id. The callback must not escape the supplied
/// client or open another transaction. Never use SET on a pooled session.
export async function withUserTransaction<T>(
  db: PrismaClient,
  userId: string,
  run: (tx: Prisma.TransactionClient) => Promise<T>,
): Promise<T> {
  if (!userId || userId.length > 128 || !userId.trim()) throw new Error("Missing authenticated identity");
  return db.$transaction(async tx => {
    await tx.$queryRaw`SELECT set_config('app.user_id', ${userId}, true)`;
    return run(tx);
  });
}
