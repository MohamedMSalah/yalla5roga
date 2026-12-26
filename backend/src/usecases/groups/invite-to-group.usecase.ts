import { getAppDownloadUrl } from "../../config/notifications.js";
import {prisma} from "../../config/database.js";
import {enabled} from "../../services/whatsapp/invitations.js";
import {buildWhatsAppClickToChatUrl,buildInvitationMessage} from "../../services/whatsapp/invitation-message.js";
import type { IGroupInvitationRepository } from "../../repositories/groups/i-group-invitation.repository.js";
import { GroupInvitationRepository } from "../../repositories/groups/group-invitation.repository.js";
import type { IGroupRepository } from "../../repositories/groups/i-group.repository.js";
import { GroupRepository } from "../../repositories/groups/group.repository.js";
import type { IUserRepository } from "../../repositories/users/i-user.repository.js";
import { UserRepository } from "../../repositories/users/user.repository.js";
import { invitationExpiresAt } from "../../services/groups/invitation-policy.js";
import { primaryInviteDeepLink } from "../../services/notifications/deep-link.js";
import {
  FirebaseVerifiedPhoneLookup,
  type VerifiedPhoneLookup,
} from "../../services/phone/firebase-verified-phone.js";
import { normalizePhoneNumber } from "../../services/phone/normalize-phone.js";
import type { GroupInvitation } from "../../types/groups/group-invitation.types.js";
import type { GroupMember } from "../../types/groups/group.types.js";
import { ForbiddenError, NotFoundError } from "../../utils/errors.js";
import { emitDataChange, publishGroupChange,
} from "../../realtime/data-changes.js";

export type InviteToGroupInput = {
  groupId: string;
  phoneNumber: string;
  whatsappOptIn?: boolean;
  invitedByUserId: string;
};

export type InviteToGroupResult =
  | { outcome: "member_added"; member: GroupMember }
  | { outcome: "already_member"; member: GroupMember }
  | {
      outcome: "invited";
      invitation: GroupInvitation;
      whatsappUrl: string | null;
      notificationQueued: boolean;
      deepLink: string;
    }
  | {
      outcome: "already_pending";
      invitation: GroupInvitation;
      whatsappUrl: string | null;
      notificationQueued: boolean;
      deepLink: string;
    };

export class InviteToGroupUseCase {
  constructor(
    private readonly groups: IGroupRepository = new GroupRepository(),
    private readonly invitations: IGroupInvitationRepository = new GroupInvitationRepository(),
    private readonly users: IUserRepository = new UserRepository(),
    private readonly verifiedPhones: VerifiedPhoneLookup = new FirebaseVerifiedPhoneLookup(),
    private readonly now: () => Date = () => new Date(),
  ) {}

  async execute(input: InviteToGroupInput): Promise<InviteToGroupResult> {
    const phone = normalizePhoneNumber(input.phoneNumber);

    const group = await this.groups.findById(input.groupId);
    if (!group) throw new NotFoundError("Group");

    const inviter = await this.groups.findMember(
      input.groupId,
      input.invitedByUserId,
    );
    if (!inviter) {
      throw new ForbiddenError("Only group members can invite");
    }

    const verifiedId = await this.verifiedPhones.findUserIdByVerifiedPhone(phone);
    if (verifiedId && (await this.users.findById(verifiedId))?.phone === phone) {
      const member = await this.groups.findMember(input.groupId, verifiedId);
      if (member) return { outcome: "already_member", member };
    }

    const now = this.now();
    const pending = await this.invitations.findPending(input.groupId, phone, now,
    );
    const result = pending
      ? { created: false, invitation: pending }
      : await this.invitations.createPending({
          group_id: input.groupId,
          invited_by_user_id: input.invitedByUserId,
          invited_phone: phone,
          expires_at: invitationExpiresAt(now),
        }, now,
        );

    // Registration can finish between the first Firebase lookup and the
    // pending insert. Recheck after persistence and claim only live rows.
    const registeredId = await this.verifiedPhones.findUserIdByVerifiedPhone(phone);
    const hasAppAccount = Boolean(registeredId && (await this.users.findById(registeredId))?.phone === phone,
    );
    if (registeredId && hasAppAccount) {
      const claimed = await this.invitations.claimForVerifiedPhone(registeredId, phone,
      );
      if (claimed.length) emitDataChange({ kind: "inbox" }, [registeredId]);
      // This race-repair claim can link other groups too. The controller
      // publishes this group; publish every other committed link here.
      await Promise.all([...new Set(claimed.map((row) => row.group_id))]
        .filter((id) => id !== input.groupId)
        .map((id) => publishGroupChange(id, "group", [registeredId])),
      );
      const member = await this.groups.findMember(input.groupId, registeredId);
      if (member) {
        return {
          outcome: "already_member",
          member,
        };
      }
    }

    const deepLink=primaryInviteDeepLink({invitationId:result.invitation.id,groupId:result.invitation.group_id});
    const delivery=!hasAppAccount && enabled("group") ? await prisma.whatsapp_dispatch.findUnique({
      where:{invitation_id:result.invitation.id},select:{state:true}}):null;
    const notificationQueued=!!delivery && ["queued","sending","sent","delivered","read","unknown"].includes(delivery.state);
    const whatsappUrl=hasAppAccount || notificationQueued ? null : buildWhatsAppClickToChatUrl(phone,
      buildInvitationMessage({groupName:group.name,inviterName:(await this.users.findById(input.invitedByUserId))?.name,
        deepLink,downloadUrl:getAppDownloadUrl()}));
    return {
      outcome: result.created ? "invited" : "already_pending",
      invitation: result.invitation,
      whatsappUrl,notificationQueued,deepLink,
    };
  }
}
