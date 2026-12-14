import type { IUserRepository } from "../../repositories/users/i-user.repository.js";
import { UserRepository } from "../../repositories/users/user.repository.js";
import { issueFirebaseSession } from "../../services/auth/firebase-identity.js";
import { hashPassword, verifyPassword } from "../../services/auth/password.js";
import { toPublicUser } from "../../services/auth/to-public-user.js";
import { normalizePhoneNumber } from "../../services/phone/normalize-phone.js";
import type {
  AuthSessionResult,
  SignupInput,
} from "../../types/auth/auth.types.js";
import { FirebasePhoneIdentity } from "../../services/phone/phone-identity.js";
import { UnauthorizedError, ValidationError } from "../../utils/errors.js";
import { ClaimGroupInvitationsUseCase } from "../groups/claim-group-invitations.usecase.js";
import { truncateDisplayName } from "../users/sync-user.usecase.js";

import { deletionInProgress, phoneAlreadyRegistered } from "../../services/users/account-deletion-access.js";

export class SignupUseCase {
  constructor(
    private readonly users: IUserRepository = new UserRepository(),
    private readonly phones: Pick<FirebasePhoneIdentity, "verifyProof"> = new FirebasePhoneIdentity(),
    private readonly claims: Pick<ClaimGroupInvitationsUseCase, "execute"> = new ClaimGroupInvitationsUseCase(),
    private readonly issueSession = issueFirebaseSession,
  ) {}

  async execute(input: SignupInput): Promise<AuthSessionResult> {
    if (!input.name || !input.password || !input.phone) {
      throw new ValidationError("name, phone, and password are required");
    }

    const phone = normalizePhoneNumber(input.phone);
    const displayName = truncateDisplayName(input.name);
    if (!displayName) {
      throw new ValidationError("name is required");
    }

    const proof = await this.phones.verifyProof(input.phoneVerificationToken, { signup: true, phone });
    if (proof.phone !== phone) {
      throw new UnauthorizedError("Verified phone does not match the signup phone");
    }

    await this.assertPhoneAvailable(phone, proof.uid);
    let user = await this.users.findById(proof.uid);
    if (!user && await this.users.hasRegisteredIdentity(proof.uid)) {
      // A durable UID tombstone wins even if an identity provider ever
      // returns the old UID after removal.
      throw new UnauthorizedError("Account unavailable");
    }
    let passwordHash: string | undefined;
    if (!user) {
      passwordHash = await hashPassword(input.password);
      try {
        user = await this.users.create({
          id: proof.uid,
          name: displayName,
          phone,
          password_hash: passwordHash,
        });
      } catch (error) {
        if ((error as { code?: string }).code !== "P2002") throw error;
        await this.assertPhoneAvailable(phone, proof.uid);
        user = await this.users.findById(proof.uid);
      }
    }

    if (user?.phone === phone && !user.password_hash) {
      user = await this.users.enrollPassword(proof.uid, phone, passwordHash ?? await hashPassword(input.password));
    }

    // A retry can finish invitation claiming or session issuance without changing the account.
    if (!user?.password_hash || user.phone !== phone ||
        !(await verifyPassword(input.password, user.password_hash))) {
      throw phoneAlreadyRegistered();
    }

    await this.claims.execute({ userId: user.id, verifiedPhone: phone });
    const session = await this.issueSession(user.id);
    return { ...session, user: toPublicUser(user) };
  }

  private async assertPhoneAvailable(phone: string, uid: string) {
    const owner = await this.users.findPhoneOwner(phone);
    if (owner?.status === "deletion_pending") throw deletionInProgress();
    if (owner && owner.id !== uid) throw phoneAlreadyRegistered();
  }
}
