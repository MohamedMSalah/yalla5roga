import { recordAccountDeletion } from "../../datasources/users/account-deletion.datasource.js";
import { rememberDeletedAccounts, wasDeletionRequested } from "../../services/users/account-deletion-access.js";
import { getChatIo } from "../../realtime/chat-emitter.js";
import { emitDataChange, publishGroupChange, publishOutingChange } from "../../realtime/data-changes.js";
import { userRealtimeRoom } from "../../realtime/rooms.js";
import { errorCode, logger } from "../../monitoring/logger.js";

import { UserRepository } from "../../repositories/users/user.repository.js";
import { PasswordRecoveryRepository } from "../../repositories/auth/password-recovery.repository.js";
import { recoveryDigest } from "../auth/password-recovery.usecase.js";
import { verifyPassword } from "../../services/auth/password.js";
import { FirebasePhoneIdentity } from "../../services/phone/phone-identity.js";
import { ForbiddenError, UnauthorizedError } from "../../utils/errors.js";

const reauthRequired = () => new ForbiddenError(
  "Confirm your password or verify your phone again to delete your account",
  "ACCOUNT_DELETION_REAUTH_REQUIRED",
);

export class DeleteUserUseCase {
  constructor(
    private readonly users = new UserRepository(),
    private readonly phones = new FirebasePhoneIdentity(),
    private readonly limits = new PasswordRecoveryRepository(),
  ) {}

  async execute(uid: string, input: { currentPassword?: string; phoneVerificationToken?: string }): Promise<void> {
    if (await wasDeletionRequested(uid)) return;

    await this.limits.limit(recoveryDigest(`account-delete:${uid}`), 8, 600, new Date());
    const user = await this.users.findById(uid);
    if (!user) {
      if (await wasDeletionRequested(uid)) return;
      throw reauthRequired();
    }

    let proof: { phone: string } | { passwordHash: string };
    if (input.currentPassword && user.password_hash && await verifyPassword(input.currentPassword, user.password_hash)) {
      proof = { passwordHash: user.password_hash };
    } else if (input.phoneVerificationToken) {
      try {
        const verified = await this.phones.verifyProof(input.phoneVerificationToken,{purpose:"delete",actor:uid});
        if (verified.uid !== uid || verified.phone !== user.phone) throw reauthRequired();
        proof = { phone: verified.phone };
      } catch (error) {
        if (error instanceof UnauthorizedError) throw reauthRequired();
        throw error;
      }
    } else {
      throw reauthRequired();
    }

    const { accountKey, groups, outings, inbox } = await recordAccountDeletion(uid, proof);
    rememberDeletedAccounts([accountKey]);
    getChatIo()?.in(userRealtimeRoom(uid)).disconnectSockets(true);
    if (inbox.length) emitDataChange({ kind: "inbox" }, inbox);
    void Promise.all([
      ...groups.map(id => publishGroupChange(id, "membership")),
      ...outings.map(id => publishOutingChange(id, "outings")),
    ]).catch(error => logger.warn({ errorCode: errorCode(error) }, "Account deletion invalidation failed"));
  }
}
