import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomUUID, randomInt } from "node:crypto";
import { once } from "node:events";
import { it } from "node:test";
import express from "express";
import { prisma } from "../src/config/database.js";
import { GroupDatasource } from "../src/datasources/groups/group.datasource.js";
import { GroupInvitationDatasource } from "../src/datasources/groups/group-invitation.datasource.js";
import { GroupRepository } from "../src/repositories/groups/group.repository.js";
import { GroupInvitationRepository } from "../src/repositories/groups/group-invitation.repository.js";
import type { IUserRepository } from "../src/repositories/users/i-user.repository.js";
import { InviteToGroupUseCase } from "../src/usecases/groups/invite-to-group.usecase.js";
import { AcceptGroupInvitationUseCase } from "../src/usecases/groups/accept-group-invitation.usecase.js";
import { ClaimGroupInvitationsUseCase } from "../src/usecases/groups/claim-group-invitations.usecase.js";
import { SignupUseCase } from "../src/usecases/auth/signup.usecase.js";
import { LoginUseCase } from "../src/usecases/auth/login.usecase.js";
import { ListGroupsUseCase } from "../src/usecases/groups/list-groups.usecase.js";
import { GroupController } from "../src/controllers/groups/group.controller.js";
import { AuthController } from "../src/controllers/auth/auth.controller.js";
import { validate } from "../src/middleware/validate.middleware.js";
import { createAuthMiddleware } from "../src/middleware/auth.middleware.js";
import { errorMiddleware } from "../src/middleware/error.middleware.js";
import { signupBodySchema, loginBodySchema } from "../src/validators/auth/auth.validator.js";
import { inviteToGroupBodySchema } from "../src/validators/groups/group.validator.js";

// Real PostgreSQL queries, real controllers/use cases; Firebase proofs and
// sessions are injected. Every fixture write is inside one rolled-back txn.
it("HTTP invite -> signup/login -> PostgreSQL membership -> current-user groups", {
  skip: !isolatedDatabase,
  timeout: 90000,
}, async () => {
  const suffix = randomUUID();
  const owner = `group-test-owner-${suffix}`;
  const registered = `group-test-registered-${suffix}`;
  const future = `group-test-future-${suffix}`;
  const stranger = `group-test-stranger-${suffix}`;
  const phone = `+2010${randomInt(10000000, 99999999)}`;
  const futurePhone = `+2011${randomInt(10000000, 99999999)}`;
  const rollback = new Error("ROLLBACK_GROUP_MEMBERSHIP_FIXTURES");
  try {
    await assert.rejects(prisma.$transaction(async tx => {
      await tx.users.createMany({data:[
        {id:owner, name:"Test inviter", phone:`+2012${randomInt(10000000, 99999999)}`},
        {id:registered, name:"Registered B", phone},
        {id:stranger, name:"Unrelated", phone:`+2015${randomInt(10000000, 99999999)}`},
      ]});
      const groups = new GroupRepository(new GroupDatasource(tx));
      const group = await groups.create({name:"Membership regression", created_by:owner});
      assert.equal(group.member_count, 1);
      assert.equal((await groups.findMember(group.id, owner))?.role, "owner");
      const users = {
        findById:(id:string) => tx.users.findUnique({where:{id}}),
        findByPhone:(phone:string) => tx.users.findUnique({where:{phone}}),
        findPhoneOwner:(phone:string) => tx.users.findUnique({where:{phone},select:{id:true,status:true}}),
        hasRegisteredIdentity:async (id:string) => Boolean(await tx.users.findUnique({where:{id}})),
        create:(data:never) => tx.users.create({data}),
      } as unknown as IUserRepository;
      const invitations = new GroupInvitationRepository(new GroupInvitationDatasource(tx));
      const claims = new ClaimGroupInvitationsUseCase(invitations);
      const lookup = {findUserIdByVerifiedPhone:async (value:string) => value===phone ? registered : null};
      const invite = new InviteToGroupUseCase(groups, invitations, users, lookup);
      const gc = new GroupController(undefined,undefined,new ListGroupsUseCase(groups),undefined,undefined,undefined,undefined,invite);
      const issueSession = async (uid:string) => ({uid,idToken:"test-id",customToken:"test-custom",refreshToken:"test-refresh",expiresIn:"3600"});
      const ac = new AuthController(
        new LoginUseCase(users,{verifiedPhone:async () => futurePhone},claims,issueSession),
        new SignupUseCase(users,{verifyProof:async () => ({uid:future,phone:futurePhone})},claims,issueSession),
      );
      const app = express(); app.use(express.json());
      app.post("/api/auth/signup",validate({body:signupBodySchema}),ac.signupHandler);
      app.post("/api/auth/login",validate({body:loginBodySchema}),ac.loginHandler);
      app.use(createAuthMiddleware(async token => ({uid:token}) as never));
      app.post("/api/groups/:id/invitations",validate({body:inviteToGroupBodySchema}),gc.invite);
      app.get("/api/groups/cuser",gc.listForCuser);
      app.post("/api/invitations/:id/accept", async (req, res) => {
        const decision = await new AcceptGroupInvitationUseCase(invitations, groups).execute({ invitationId: req.params.id, userId: req.user!.uid });
        res.json({success:true, data:decision});
      });
      app.use(errorMiddleware);
      const server = app.listen(0,"127.0.0.1"); await once(server,"listening");
      const address = server.address(); assert.ok(address && typeof address!=="string");
      const base = `http://127.0.0.1:${address.port}`;
      async function request(path:string, uid:string, body?:unknown) {
        const response = await fetch(base+path,{method:body ? "POST":"GET",headers:{authorization:`Bearer ${uid}`,"content-type":"application/json"},body:body ? JSON.stringify(body):undefined});
        return {status:response.status, body:await response.json() as any};
      }
      try {
        assert.equal((await request("/api/groups/cuser",registered)).body.data.length,0);
        const registeredInvite = await request(`/api/groups/${group.id}/invitations`, owner, {phoneNumber:phone});
        assert.equal(registeredInvite.status,201);
        assert.equal(registeredInvite.body.data.outcome,"invited");
        assert.equal((await request("/api/groups/cuser",registered)).body.data.length,0);
        const registeredInviteId = registeredInvite.body.data.invitation_id;
        assert.equal((await request(`/api/invitations/${registeredInviteId}/accept`,stranger,{})).status,403);
        assert.equal((await request(`/api/invitations/${registeredInviteId}/accept`,registered,{})).body.data.status,"accepted");
        const list = await request("/api/groups/cuser",registered);
        assert.equal(list.status,200); assert.equal(list.body.data[0].id,group.id); assert.equal(list.body.data[0].my_role,"member");
        assert.equal((await request("/api/groups/cuser",stranger)).body.data.length,0);
        assert.equal((await request(`/api/groups/${group.id}/invitations`,owner,{phoneNumber:phone})).body.data.outcome,"already_member");
        const pending = await request(`/api/groups/${group.id}/invitations`,owner,{phoneNumber:futurePhone});
        assert.equal(pending.body.data.outcome,"invited");
        const inviteId = pending.body.data.invitation_id;
        const before = await tx.group_invitations.findUniqueOrThrow({where:{id:inviteId}});
        assert.equal(before.invitee_user_id,null); assert.equal(before.invited_phone,futurePhone); assert.equal(before.group_id,group.id);
        const signup = await request("/api/auth/signup",future,{name:"Future B",phone:futurePhone,password:"secret123",phoneVerificationToken:"injected-verified-proof"});
        assert.equal(signup.status,201); assert.equal(signup.body.data.uid,future);
        assert.equal(signup.body.data.user.location_onboarding_completed, false);
        const retry = await request("/api/auth/signup",future,{name:"Ignored retry name",phone:futurePhone,password:"secret123",phoneVerificationToken:"injected-verified-proof"});
        assert.equal(retry.status, 201);
        assert.equal(retry.body.data.user.name, "Future B");
        assert.equal(retry.body.data.user.has_password, true);
        assert.equal("password_hash" in retry.body.data.user, false);
        const after = await tx.group_invitations.findUniqueOrThrow({where:{id:inviteId}});
        assert.equal(after.status,"pending"); assert.equal(after.invitee_user_id,future);
        assert.equal((await request("/api/groups/cuser",future)).body.data.length,0);
        assert.equal((await request(`/api/invitations/${inviteId}/accept`,future,{})).body.data.status,"accepted");
        assert.equal((await request("/api/groups/cuser",future)).body.data[0].id,group.id);
        const login = () => request("/api/auth/login",future,{phone:futurePhone,password:"secret123"});
        const pendingLogin = await login();
        assert.equal(pendingLogin.status, 200);
        assert.equal(pendingLogin.body.data.user.location_onboarding_completed, false);
        const first = await tx.saved_locations.create({ data: {
          user_id: future, name: "Fixture home", location_type: "home", latitude: 30, longitude: 31,
        } });
        const completedLogin = await login();
        assert.equal(completedLogin.status, 200);
        assert.equal(completedLogin.body.data.user.location_onboarding_completed, true);
        await tx.saved_locations.delete({ where: { id: first.id } });
        const resetLogin = await login();
        assert.equal(resetLogin.status, 200);
        assert.equal(resetLogin.body.data.user.location_onboarding_completed, false);
        assert.equal(await tx.group_members.count({where:{group_id:group.id,user_id:future}}),1);
        assert.equal(await tx.group_members.count({where:{group_id:group.id}}),3);
        const ownerNotification = await tx.notifications.findFirst({
          where: { user_id: owner, group_id: group.id, event_key: { startsWith: "group_created:" } },
        });
        assert.ok(ownerNotification);
        console.log("Verified invite linkage, explicit acceptance, login, group isolation and notification persistence.");
      } finally {server.closeAllConnections(); await new Promise<void>((resolve,reject) => server.close(error => error ? reject(error):resolve()));}
      throw rollback;
    },{timeout:80000,maxWait:10000}), error => error===rollback);
    assert.equal(await prisma.users.count({where:{id:{in:[owner,registered,future,stranger]}}}),0);
    console.log("Verified: transaction rolled back; no fixture accounts persisted.");
  } finally {await prisma.$disconnect();}
});
