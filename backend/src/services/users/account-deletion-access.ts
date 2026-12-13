import { createHash } from "node:crypto";
import { prisma } from "../../config/database.js";
import { ConflictError, UnauthorizedError } from "../../utils/errors.js";

const deletedAccounts = new Set<string>();
export const deletedAccountPlaceholder = "system:deleted-account";

export function accountDeletionKey(uid: string): string {
  return createHash("sha256").update(uid).digest("hex");
}

export function rememberDeletedAccounts(keys: Iterable<string>): void {
  for (const key of keys) deletedAccounts.add(key);
}

export function isDeletedAccount(uid: string): boolean {
  return uid === deletedAccountPlaceholder || deletedAccounts.has(accountDeletionKey(uid));
}

export function deletionInProgress() {
  return new ConflictError("Account deletion is in progress. Try again later.", "ACCOUNT_DELETION_IN_PROGRESS");
}

export function phoneAlreadyRegistered() {
  return new ConflictError("This phone number is already associated with another account", "PHONE_ALREADY_REGISTERED");
}

export function deletedSession() {
  return new UnauthorizedError("Account deletion was accepted", "ACCOUNT_DELETION_ACCEPTED");
}

export async function wasDeletionRequested(uid: string): Promise<boolean> {
  return isDeletedAccount(uid) || Boolean(await prisma.account_deletions.findUnique({
    where: { account_key: accountDeletionKey(uid) }, select: { account_key: true },
  }));
}

/** Check the account and its durable deletion journal in one database snapshot. */
export async function requireSessionAccount(uid: string, allowUnprovisioned = false): Promise<void> {
  if (!isDeletedAccount(uid)) {
    const [account] = await prisma.$queryRaw<Array<{ status: string | null; deleted: boolean }>>`
      SELECT (SELECT status::text FROM users WHERE id = ${uid}) AS status,
             EXISTS (SELECT FROM account_deletions WHERE account_key = ${accountDeletionKey(uid)}) AS deleted
    `;
    if (account.deleted || account.status === "deletion_pending" || account.status === "deleted") {
      throw deletedSession();
    }
    if (account.status === "active" || (account.status === null && allowUnprovisioned)) return;
    throw new UnauthorizedError("Account unavailable");
  }
  throw deletedSession();
}
