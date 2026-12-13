import { prisma } from "../../config/database.js";
import { getFirebaseAuth } from "../../config/firebase.js";
import { signInWithCustomTokenSession } from "../../config/firebase-client.js";
import type { FirebaseSession } from "../../config/firebase-client.js";
import { mapFirebaseAuthError } from "./firebase-auth-errors.js";
import { isDeletedAccount, requireSessionAccount } from "../users/account-deletion-access.js";
import { UnauthorizedError } from "../../utils/errors.js";

/**
 * Mints a Firebase custom token and exchanges it for an ID token session
 * so API clients keep using Bearer Firebase ID tokens.
 */
export async function issueFirebaseSession(
  uid: string,
): Promise<FirebaseSession> {
  if (isDeletedAccount(uid)) throw new UnauthorizedError("Account deleted");
  try {
    // Deletion takes the exclusive lock before it starts the Firebase hold.
    // Finish minting any in-flight custom token before that clock starts.
    const customToken = await prisma.$transaction(async tx => {
      const rows = await tx.$queryRaw<Array<{ id: string }>>`
        SELECT id FROM users WHERE id=${uid} AND status='active' FOR SHARE
      `;
      if (!rows.length) throw new UnauthorizedError("Account unavailable");
      return getFirebaseAuth().createCustomToken(uid);
    });
    if (isDeletedAccount(uid)) throw new UnauthorizedError("Account deleted");
    const session = await signInWithCustomTokenSession(customToken);
    await requireSessionAccount(uid);
    return session;
  } catch (error) {
    throw mapFirebaseAuthError(error);
  }
}
