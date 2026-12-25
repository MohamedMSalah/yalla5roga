import assert from "node:assert/strict";
import { describe, it } from "node:test";
import type { IGroupInvitationRepository } from "../src/repositories/groups/i-group-invitation.repository.js";
import type { IGroupRepository } from "../src/repositories/groups/i-group.repository.js";
import type { IUserRepository } from "../src/repositories/users/i-user.repository.js";
import { hashPassword } from "../src/services/auth/password.js";
import {
  normalizePhoneNumber,
  tryNormalizePhoneNumber,
} from "../src/services/phone/normalize-phone.js";
import type { Group, GroupMember } from "../src/types/groups/group.types.js";
import type { User } from "../src/types/users/user.types.js";
import { LoginUseCase } from "../src/usecases/auth/login.usecase.js";
import { SignupUseCase } from "../src/usecases/auth/signup.usecase.js";
import { AddGroupMemberUseCase } from "../src/usecases/groups/add-group-member.usecase.js";
import { InviteToGroupUseCase } from "../src/usecases/groups/invite-to-group.usecase.js";
import { ValidationError } from "../src/utils/errors.js";
import {
  loginBodySchema,
  recoveryStartBodySchema,
  signupBodySchema,
} from "../src/validators/auth/auth.validator.js";
import {
  addGroupMemberBodySchema,
  inviteToGroupBodySchema,
} from "../src/validators/groups/group.validator.js";
import {
  listUsersQuerySchema,
  syncUserBodySchema,
  updateUserBodySchema,
} from "../src/validators/users/user.validator.js";

const E164 = "+201012345678";
const GROUP_ID = "11111111-1111-4111-8111-111111111111";

describe("Egyptian (+20) phone normalization", () => {
  it("normalizes 01012345678 and 1012345678 to +201012345678", () => {
    assert.equal(tryNormalizePhoneNumber("01012345678"), E164);
    assert.equal(tryNormalizePhoneNumber("1012345678"), E164);
    assert.equal(normalizePhoneNumber("01012345678"), E164);
    assert.equal(normalizePhoneNumber("1012345678"), E164);
  });

  it("accepts all valid Egyptian mobile prefixes with and without leading zero", () => {
    for (const prefix of ["10", "11", "12", "15"]) {
      const local10 = `${prefix}12345678`;
      const local11 = `0${local10}`;
      const expected = `+20${local10}`;

      assert.equal(normalizePhoneNumber(local10), expected);
      assert.equal(normalizePhoneNumber(local11), expected);
      assert.equal(normalizePhoneNumber(`+20${local10}`), expected);
      assert.equal(normalizePhoneNumber(`+20${local11}`), expected);
      assert.equal(normalizePhoneNumber(`0020${local10}`), expected);
      assert.equal(normalizePhoneNumber(`0020${local11}`), expected);
      assert.equal(normalizePhoneNumber(`20${local10}`), expected);
      assert.equal(normalizePhoneNumber(`20${local11}`), expected);
      assert.equal(normalizePhoneNumber(`0${prefix} 1234-5678`), expected);
    }
  });

  it("rejects invalid Egyptian mobile numbers and lengths", () => {
    for (const invalid of [
      "0101234567",
      "10123456789",
      "01312345678",
      "1312345678",
      "01412345678",
      "00101234567",
      "0223456789",
      "+20101234567",
      "+201312345678",
      "abc",
      "12345",
      "",
    ]) {
      assert.equal(
        tryNormalizePhoneNumber(invalid),
        null,
        `Expected null for ${invalid}`,
      );
      assert.throws(() => normalizePhoneNumber(invalid), ValidationError);
    }
  });

  it("preserves non-Egyptian international phone normalization", () => {
    assert.equal(normalizePhoneNumber("+12025550101"), "+12025550101");
    assert.equal(normalizePhoneNumber("+447911123456"), "+447911123456");
    assert.equal(normalizePhoneNumber("00447911123456"), "+447911123456");
    assert.equal(normalizePhoneNumber("+966501234567"), "+966501234567");
    assert.equal(normalizePhoneNumber("+971501234567"), "+971501234567");
    assert.equal(normalizePhoneNumber("+390669821234"), "+390669821234");
  });
});

describe("phone request validation schemas", () => {
  it("accepts both 10-digit and 11-digit Egyptian inputs across auth, user, and group schemas", () => {
    for (const phone of ["01012345678", "1012345678", "+2001012345678", "010 1234 5678"]) {
      assert.equal(loginBodySchema.safeParse({ phone, password: "Password1!" }).success, true);
      assert.equal(
        signupBodySchema.safeParse({
          name: "Test User",
          password: "Password1!",
          phone,
          phoneVerificationToken: "proof",
        }).success,
        true,
      );
      assert.equal(recoveryStartBodySchema.safeParse({ phone }).success, true);
      assert.equal(syncUserBodySchema.safeParse({ phone }).success, true);
      assert.equal(updateUserBodySchema.safeParse({ phone }).success, true);
      assert.equal(addGroupMemberBodySchema.safeParse({ phoneNumber: phone }).success, true);
      assert.equal(inviteToGroupBodySchema.safeParse({ phoneNumber: phone }).success, true);
    }

    assert.equal(listUsersQuerySchema.parse({ phone: "01012345678" }).phone, E164);
    assert.equal(listUsersQuerySchema.parse({ phone: "1012345678" }).phone, E164);

    assert.equal(
      syncUserBodySchema.safeParse({
        phone: "01012345678",
        phoneNumber: "1012345678",
      }).success,
      true,
    );
    assert.equal(
      updateUserBodySchema.safeParse({
        phone: "01012345678",
        phoneNumber: "1012345678",
      }).success,
      true,
    );
  });
});

describe("use cases normalize Egyptian phone inputs identically", () => {
  it("LoginUseCase and SignupUseCase pass +201012345678 for both forms", async () => {
    const queriedPhones: string[] = [];
    const passwordHash = await hashPassword("Password1!");
    const user = {
      id: "uid-1",
      name: "Test",
      phone: E164,
      password_hash: passwordHash,
      image_url: null,
      created_at: new Date(),
      updated_at: new Date(),
      password_updated_at: null,
    } as User;

    const users = {
      findById: async (id: string) => (id === user.id ? user : null),
      findByPhone: async (phone: string) => {
        queriedPhones.push(phone);
        return phone === E164 ? user : null;
      },
      findPhoneOwner: async () => null,
      hasRegisteredIdentity: async () => false,
      create: async (data: Partial<User> & { id: string }) => ({ ...user, ...data }),
    } as unknown as IUserRepository;

    const claims = { execute: async () => [] };
    const session = async (uid: string) => ({
      uid,
      idToken: "id",
      refreshToken: "refresh",
      customToken: "custom",
      expiresIn: "3600",
    });

    const login = new LoginUseCase(
      users,
      { verifiedPhone: async () => E164 },
      claims,
      session,
    );
    await login.execute({ phone: "01012345678", password: "Password1!" });
    await login.execute({ phone: "1012345678", password: "Password1!" });
    assert.deepEqual(queriedPhones, [E164, E164]);

    const verifiedInputs: string[] = [];
    const signup = new SignupUseCase(
      users,
      {
        verifyProof: async (_token, opts) => {
          if ("phone" in opts) verifiedInputs.push(opts.phone);
          return { uid: "uid-1", phone: E164 };
        },
      },
      claims,
      session,
    );
    await signup.execute({
      name: "Test",
      phone: "01012345678",
      password: "Password1!",
      phoneVerificationToken: "proof-1",
    });
    await signup.execute({
      name: "Test",
      phone: "1012345678",
      password: "Password1!",
      phoneVerificationToken: "proof-2",
    });
    assert.deepEqual(verifiedInputs, [E164, E164]);
  });

  it("AddGroupMemberUseCase and InviteToGroupUseCase normalize both forms to +201012345678", async () => {
    const dbPhones: string[] = [];
    const firebasePhones: string[] = [];
    const ownerMember = {
      group_id: GROUP_ID,
      user_id: "owner-1",
      role: "owner",
      joined_at: new Date(),
    } as GroupMember;
    const targetUser = { id: "target-1", name: "Target", phone: E164 } as User;

    const groups = {
      findById: async () => ({ id: GROUP_ID, name: "Squad" }) as Group,
      findMember: async (_groupId: string, userId: string) =>
        userId === "owner-1" ? ownerMember : null,
      addMember: async () => ownerMember,
    } as unknown as IGroupRepository;

    const users = {
      findById: async (id: string) => (id === targetUser.id ? targetUser : null),
      findByPhone: async (phone: string) => {
        dbPhones.push(phone);
        return targetUser;
      },
    } as unknown as IUserRepository;

    const verifiedPhones = {
      findUserIdByVerifiedPhone: async (phone: string) => {
        firebasePhones.push(phone);
        return targetUser.id;
      },
    };

    const addMember = new AddGroupMemberUseCase(groups, users, verifiedPhones as never);
    await addMember.execute("owner-1", { group_id: GROUP_ID, phoneNumber: "01012345678" });
    await addMember.execute("owner-1", { group_id: GROUP_ID, phoneNumber: "1012345678" });
    assert.deepEqual(dbPhones, [E164, E164]);
    assert.deepEqual(firebasePhones, [E164, E164]);

    const invitePhones: string[] = [];
    const invitations = {
      findPending: async (_groupId: string, phone: string) => {
        invitePhones.push(phone);
        return null;
      },
      createPending: async (input: { invited_phone: string }) => ({
        created: true,
        invitation: {
          id: "inv-1",
          group_id: GROUP_ID,
          invited_by_user_id: "owner-1",
          invited_phone: input.invited_phone,
          user_id: null,
          status: "pending",
          expires_at: new Date(Date.now() + 86400_000),
          created_at: new Date(),
          updated_at: new Date(),
        },
      }),
      claimForVerifiedPhone: async () => [],
    } as unknown as IGroupInvitationRepository;

    firebasePhones.length = 0;
    const invite = new InviteToGroupUseCase(groups, invitations, users, verifiedPhones);
    await invite.execute({
      groupId: GROUP_ID,
      phoneNumber: "01012345678",
      invitedByUserId: "owner-1",
    });
    await invite.execute({
      groupId: GROUP_ID,
      phoneNumber: "1012345678",
      invitedByUserId: "owner-1",
    });
    assert.deepEqual(invitePhones, [E164, E164]);
    assert.ok(firebasePhones.every((p) => p === E164));
  });
});
