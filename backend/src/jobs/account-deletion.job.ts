import { prisma } from "../config/database.js";
import { getFirebaseAuth } from "../config/firebase.js";
import { scheduleJob } from "../monitoring/jobs.js";
import { errorCode, logger } from "../monitoring/logger.js";
import { MediaService } from "../services/media/media.service.js";
import { rememberDeletedAccounts } from "../services/users/account-deletion-access.js";

// A custom token can be exchanged for an hour. Keep the old Firebase UID
// disabled throughout that interval, with five minutes for clock skew.
const customTokenLifetimeMs = 65 * 60_000;
const retryMs = 5 * 60_000;
const firebaseIdentity = {
  disable: async (uid: string) => {
    const auth = getFirebaseAuth();
    await auth.updateUser(uid, { disabled: true });
    await auth.revokeRefreshTokens(uid);
  },
  delete: (uid: string) => getFirebaseAuth().deleteUser(uid),
};

export async function loadDeletedAccounts(): Promise<void> {
  const rows = await prisma.account_deletions.findMany({ select: { account_key: true } });
  rememberDeletedAccounts(rows.map(({ account_key }) => account_key));
}

export async function processAccountDeletions(
  identity: { disable(uid: string): Promise<unknown>; delete(uid: string): Promise<void> } = firebaseIdentity,
  media: Pick<MediaService, "purgeObject"> = new MediaService(),
): Promise<void> {
  const now = new Date();
  const identityCutoff = new Date(now.getTime() - customTokenLifetimeMs);
  const available = { OR: [{ retry_after: null }, { retry_after: { lte: now } }] };
  const jobs = await prisma.account_deletions.findMany({
    where: {
      completed_at: null,
      AND: [available, { OR: [
        { firebase_uid: { not: null }, OR: [{ firebase_disabled_at: null }, { requested_at: { lte: identityCutoff } }] },
        { account_deletion_media_via_account_key: { some: { purge_after: { lte: now } } } },
        { firebase_uid: null, account_deletion_media_via_account_key: { none: {} } },
      ] }],
    },
    orderBy: { requested_at: "asc" },
    include: {
      account_deletion_media_via_account_key: { where: { purge_after: { lte: now } }, take: 50, orderBy: { purge_after: "asc" } },
    },
    take: 20,
  });

  let failed = false;
  for (const job of jobs) {
    const accountKey = job.account_key;
    const retryAt = new Date(Date.now() + retryMs);
    const claimed = await prisma.account_deletions.updateMany({
      where: { account_key: accountKey, completed_at: null, attempts: job.attempts, ...available },
      data: { status: "processing", attempts: { increment: 1 }, retry_after: retryAt },
    });
    if (!claimed.count) continue;
    const owned = { account_key: accountKey, attempts: job.attempts + 1 };
    let failureCode: string | null = null;
    try {
      if (job.firebase_uid) {
        if (!job.firebase_disabled_at) {
          try {
            await identity.disable(job.firebase_uid);
          } catch (error) {
            if (errorCode(error) !== "auth/user-not-found") throw error;
          }
          await prisma.account_deletions.updateMany({ where: owned, data: { firebase_disabled_at: now } });
        }
        if (job.requested_at <= identityCutoff) {
          try {
            await identity.delete(job.firebase_uid);
          } catch (error) {
            if (errorCode(error) !== "auth/user-not-found") throw error;
          }
          await prisma.account_deletions.updateMany({
            where: owned, data: { firebase_uid: null, firebase_deleted_at: now },
          });
        }
      }
    } catch (error) {
      failureCode = errorCode(error).slice(0, 64);
      logger.warn({ errorCode: failureCode }, "Account deletion identity cleanup failed");
    }

    for (const object of job.account_deletion_media_via_account_key) {
      const where = { account_key: accountKey, bucket: object.bucket, object_key: object.object_key };
      try {
        await media.purgeObject(object);
        await prisma.account_deletion_media.deleteMany({ where });
      } catch (error) {
        failureCode = errorCode(error).slice(0, 64);
        await prisma.account_deletion_media.updateMany({
          where, data: { status: "failed", attempts: { increment: 1 } },
        });
        logger.warn({ errorCode: failureCode }, "Account deletion media cleanup failed");
      }
    }

    await prisma.account_deletions.updateMany({
      where: { ...owned, media_deleted_at: null, account_deletion_media_via_account_key: { none: {} } },
      data: { media_deleted_at: now },
    });
    if (failureCode) {
      failed = true;
      await prisma.account_deletions.updateMany({
        where: owned, data: { status: "partial", last_error_code: failureCode, retry_after: retryAt },
      });
      continue;
    }
    const completed = await prisma.$transaction(async tx => {
      const finishedAt = new Date();
      const complete = await tx.account_deletions.updateMany({
        where: { ...owned, database_deleted_at: { not: null }, firebase_uid: null,
          firebase_deleted_at: { not: null }, media_deleted_at: { not: null },
          account_deletion_media_via_account_key: { none: {} } },
        data: { status: "completed", completed_at: finishedAt, retry_after: null, last_error_code: null },
      });
      if (!complete.count) return false;
      if (job.user_id) {
        await tx.users.update({
          where: { id: job.user_id, status: "deletion_pending" },
          data: { status: "deleted", phone: null, deleted_at: finishedAt },
        });
      }
      return true;
    });
    if (!completed) {
      await prisma.account_deletions.updateMany({
        where: owned, data: { status: "partial", retry_after: null, last_error_code: null },
      });
    }
  }
  if (failed) throw new Error("Account deletion cleanup will be retried");
}

export function startAccountDeletionJob() {
  const media = new MediaService();
  return scheduleJob("account_deletion", 60_000, () => processAccountDeletions(undefined, media));
}
