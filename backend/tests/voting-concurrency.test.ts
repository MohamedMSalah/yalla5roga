import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { setTimeout as delay } from "node:timers/promises";
import test from "node:test";
import { PrismaClient } from "@prisma/client";
import { endVotingRound, futureSchedule, manualCandidate, seedOutingGroup } from "./support/outing-v2-fixtures.js";
import { CreateOutingUseCase } from "../src/usecases/outings/create-outing.usecase.js";
import {
  CastVoteUseCase,
  CreateVoteOptionUseCase,
  ReplaceVoteOptionsUseCase,
  TieBreakUseCase,
} from "../src/usecases/outings/voting.usecase.js";
import { closeVotingByDeadline } from "../src/services/outings/vote-resolution.js";

const prisma = new PrismaClient();

async function seedUser(suffix: string) {
  const id = `conc_${suffix}_${randomUUID().slice(0, 8)}`;
  await prisma.users.create({
    data: { id, name: suffix.slice(0, 30), phone: `+2011${randomInt(10000000, 99999999)}` },
  });
  return id;
}

test("concurrent votes deduplicate each option within the current round", { skip: !isolatedDatabase }, async () => {
  const owner = await seedUser("owner");
  const voter = await seedUser("voter");
  let outingId = "";
  let groupId = "";

  try {
    const group = await seedOutingGroup(prisma, "Conc Group", owner, [voter]);
    groupId = group.id;

    const outing = await new CreateOutingUseCase().execute({
      title: "Race Vote",
      created_by: owner,
      group_id: group.id,
      scheduled_at: futureSchedule(),
      vote_deadline_hours: 6,
    });
    outingId = outing.id;

    const options = new CreateVoteOptionUseCase();
    const a = await options.execute(owner, {
      outing_id: outing.id,
      ...manualCandidate, label: "A",
    });
    const b = await options.execute(owner, {
      outing_id: outing.id,
      ...manualCandidate, label: "B",
    });

    const cast = new CastVoteUseCase();
    await Promise.all([
      cast.execute(outing.id, voter, a.id),
      cast.execute(outing.id, voter, b.id),
      cast.execute(outing.id, voter, a.id),
    ]);

    const votes = await prisma.outing_votes.findMany({
      where: { outing_id: outing.id, user_id: voter },
    });
    assert.deepEqual(new Set(votes.map(vote => vote.option_id)), new Set([a.id, b.id]));
    assert.equal(votes.length, 2);
    assert.ok(votes.every(vote => vote.round_number === 1));
  } finally {
    if (outingId) await prisma.outings.deleteMany({ where: { id: outingId } });
    if (groupId) await prisma.groups.deleteMany({ where: { id: groupId } });
    await prisma.users.deleteMany({ where: { id: { in: [owner, voter] } } });
  }
});

test("parallel deadline close and dual tie-break are idempotent", { skip: !isolatedDatabase }, async () => {
  const owner = await seedUser("own");
  const m1 = await seedUser("m1");
  const m2 = await seedUser("m2");
  let outingId = "";
  let groupId = "";

  try {
    const group = await seedOutingGroup(prisma, "Tie Conc", owner, [m1, m2]);
    groupId = group.id;

    const outing = await new CreateOutingUseCase().execute({
      title: "Tie Race",
      created_by: owner,
      group_id: group.id,
      scheduled_at: futureSchedule(),
      vote_deadline_hours: 6,
    });
    outingId = outing.id;

    const options = new CreateVoteOptionUseCase();
    const a = await options.execute(owner, {
      outing_id: outing.id,
      ...manualCandidate, label: "A",
    });
    const b = await options.execute(owner, {
      outing_id: outing.id,
      ...manualCandidate, label: "B",
    });

    const cast = new CastVoteUseCase();
    await cast.execute(outing.id, owner, a.id);
    await cast.execute(outing.id, m1, b.id);

    await endVotingRound(prisma, outing.id);

    const [c1, c2] = await Promise.all([
      closeVotingByDeadline(outing.id),
      closeVotingByDeadline(outing.id),
    ]);
    const closed = c1 ?? c2;
    assert.ok(closed);
    assert.equal(closed.outcome, "tie");

    const [t1, t2] = await Promise.all([
      new TieBreakUseCase().execute(outing.id, owner),
      new TieBreakUseCase().execute(outing.id, owner),
    ]);
    assert.equal(t1.winningOptionId, t2.winningOptionId);
    assert.equal(t1.outcome, "confirmed");
  } finally {
    if (outingId) await prisma.outings.deleteMany({ where: { id: outingId } });
    if (groupId) await prisma.groups.deleteMany({ where: { id: groupId } });
    await prisma.users.deleteMany({
      where: { id: { in: [owner, m1, m2] } },
    });
    await prisma.$disconnect();
  }
});

test("replace vote options clears prior votes atomically", { skip: !isolatedDatabase }, async () => {
  const owner = await seedUser("rep");
  const voter = await seedUser("vot");
  let outingId = "";
  let groupId = "";

  try {
    const group = await seedOutingGroup(prisma, "Replace", owner, [voter]);
    groupId = group.id;

    const outing = await new CreateOutingUseCase().execute({
      title: "Replace Ops",
      created_by: owner,
      group_id: group.id,
      scheduled_at: futureSchedule(),
      vote_deadline_hours: 12,
    });
    outingId = outing.id;
    const deadline = outing.vote_ends_at;

    const createOpt = new CreateVoteOptionUseCase();
    const old = await createOpt.execute(owner, {
      outing_id: outing.id,
      ...manualCandidate, label: "Old",
    });
    await new CastVoteUseCase().execute(outing.id, voter, old.id);

    const replaced = await new ReplaceVoteOptionsUseCase().execute(
      outing.id,
      owner,
      [{ ...manualCandidate, label: "New1" }, { ...manualCandidate, label: "New2" }],
    );
    assert.equal(replaced.length, 2);

    const votes = await prisma.outing_votes.count({
      where: { outing_id: outing.id },
    });
    assert.equal(votes, 0);

    const refreshed = await prisma.outing_voting_rounds.findUnique({
      where: { outing_id_round_number: { outing_id: outing.id, round_number: 1 } },
    });
    assert.equal(
      refreshed?.ends_at.toISOString(),
      deadline?.toISOString(),
    );
  } finally {
    if (outingId) await prisma.outings.deleteMany({ where: { id: outingId } });
    if (groupId) await prisma.groups.deleteMany({ where: { id: groupId } });
    await prisma.users.deleteMany({ where: { id: { in: [owner, voter] } } });
  }
});

test("participant and account revocation remove open selections and preserve selections after deadline", {
  skip: !isolatedDatabase,
}, async () => {
  const owner = await seedUser("elig-owner");
  const voter = await seedUser("elig-voter");
  const disabled = await seedUser("elig-disabled");
  const groups: string[] = [];
  const outings: string[] = [];
  try {
    const group = await seedOutingGroup(prisma, "Eligibility boundary", owner,[voter,disabled]);
    groups.push(group.id);
    const create = new CreateOutingUseCase();
    const cast = new CastVoteUseCase();
    async function withBallots(title: string) {
      const outing = await create.execute({
        title, created_by: owner, group_id: group.id, scheduled_at: futureSchedule(), vote_deadline_hours: 2,
        initial_vote_options: [
          { ...manualCandidate,label:"First" }, { ...manualCandidate,longitude:31.1,label:"Second" },
        ],
      });
      outings.push(outing.id);
      const [first,second] = await prisma.outing_vote_options.findMany({
        where:{outing_id:outing.id},orderBy:{sort_order:"asc"},
      });
      await cast.execute(outing.id,owner,first.id);
      await cast.execute(outing.id,voter,second.id);
      await cast.execute(outing.id,disabled,second.id);
      return { id:outing.id, first:first.id };
    }
    const open = await withBallots("Open selections");
    const expired = await withBallots("Expired selections");
    await endVotingRound(prisma,expired.id);

    await prisma.group_members.delete({where:{group_id_user_id:{group_id:group.id,user_id:voter}}});
    await prisma.users.update({where:{id:disabled},data:{status:"disabled"}});
    assert.equal(await prisma.outing_votes.count({where:{outing_id:open.id}}),1);
    assert.equal(await prisma.outing_votes.count({where:{outing_id:expired.id}}),3);
    assert.equal((await closeVotingByDeadline(expired.id))?.outcome,"confirmed");

    await endVotingRound(prisma,open.id);
    const result = await closeVotingByDeadline(open.id);
    assert.equal(result?.outcome,"confirmed");
    assert.equal(result?.winningOptionId,open.first);
    assert.equal(await prisma.outing_votes.count({where:{outing_id:expired.id}}),3);
  } finally {
    await prisma.outings.deleteMany({where:{id:{in:outings}}});
    await prisma.groups.deleteMany({where:{id:{in:groups}}});
    await prisma.users.deleteMany({where:{id:{in:[owner,voter,disabled]}}});
  }
});

test("revoking participation finishes when the vote deletion lock spans the deadline", {
  skip: !isolatedDatabase, timeout: 15_000,
}, async () => {
  const owner = await seedUser("cutoff-owner");
  const voter = await seedUser("cutoff-voter");
  let groupId = "";
  let outingId = "";
  try {
    const group = await seedOutingGroup(prisma,"Cutoff lock fixture",owner,[voter]);
    groupId = group.id;
    const outing = await new CreateOutingUseCase().execute({
      title:"Cutoff lock fixture",created_by:owner,group_id:group.id,scheduled_at:futureSchedule(),vote_deadline_hours:2,
      initial_vote_options:[
        { ...manualCandidate,label:"Before" }, { ...manualCandidate,longitude:31.1,label:"After" },
      ],
    });
    outingId = outing.id;
    const first = await prisma.outing_vote_options.findFirstOrThrow({where:{outing_id:outing.id}});
    await new CastVoteUseCase().execute(outing.id,voter,first.id);

    const locked = Promise.withResolvers<void>();
    const unlock = Promise.withResolvers<void>();
    const hold = prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT user_id FROM outing_votes WHERE outing_id=${outing.id}::uuid AND user_id=${voter} FOR UPDATE`;
      locked.resolve();
      await unlock.promise;
    });
    let revocation: Promise<unknown> | undefined;
    try {
      await Promise.race([locked.promise,hold]);
      const deadline = new Date(Date.now()+1_500);
      await prisma.outing_voting_rounds.update({
        where:{outing_id_round_number:{outing_id:outing.id,round_number:1}},data:{ends_at:deadline},
      });
      const application = `v2-cutoff-${randomUUID()}`;
      revocation = prisma.$transaction(async tx => {
        await tx.$queryRaw`SELECT set_config('application_name',${application},true)`;
        await tx.group_members.delete({where:{group_id_user_id:{group_id:group.id,user_id:voter}}});
      });
      let waiting = false;
      while (!waiting && Date.now()<deadline.getTime()) {
        const rows = await prisma.$queryRaw<{ waiting: boolean }[]>`
          SELECT EXISTS(SELECT FROM pg_stat_activity WHERE application_name=${application} AND wait_event_type='Lock') AS waiting
        `;
        waiting = rows[0]?.waiting ?? false;
        if (!waiting) await delay(10);
      }
      assert.equal(waiting,true,"revocation must reach the vote row lock before the deadline");
      await delay(Math.max(0,deadline.getTime()-Date.now()+50));
    } finally {
      unlock.resolve();
      await hold;
      await revocation;
    }
    const participant = await prisma.outing_participants.findUniqueOrThrow({
      where:{outing_id_user_id:{outing_id:outing.id,user_id:voter}},
    });
    assert.equal(participant.status,"revoked");
    assert.equal(await prisma.outing_votes.count({where:{outing_id:outing.id,user_id:voter}}),1);
  } finally {
    if (outingId) await prisma.outings.deleteMany({where:{id:outingId}});
    if (groupId) await prisma.groups.deleteMany({where:{id:groupId}});
    await prisma.users.deleteMany({where:{id:{in:[owner,voter]}}});
  }
});
