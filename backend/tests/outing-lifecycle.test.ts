import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import test from "node:test";
import { PrismaClient } from "@prisma/client";
import { endVotingRound, futureSchedule, manualCandidate, seedOutingGroup } from "./support/outing-v2-fixtures.js";
import { CreateOutingUseCase } from "../src/usecases/outings/create-outing.usecase.js";
import { UpsertAttendanceUseCase } from "../src/usecases/outings/attendance.usecase.js";
import { UpdateOutingUseCase } from "../src/usecases/outings/update-outing.usecase.js";
import {
  CastVoteUseCase,
  ReplaceBallotUseCase,
  CreateVoteOptionUseCase,
  TieBreakUseCase,
} from "../src/usecases/outings/voting.usecase.js";
import { closeVotingByDeadline } from "../src/services/outings/vote-resolution.js";
import { ForbiddenError } from "../src/utils/errors.js";

const prisma = new PrismaClient();

async function seedUser(suffix: string) {
  const id = `test_${suffix}_${randomUUID().slice(0, 8)}`;
  await prisma.users.create({
    data: {
      id,
      name: suffix.slice(0, 30),
      phone: `+2010${randomInt(10000000, 99999999)}`,
    },
  });
  return id;
}

async function cleanup(userIds: string[], outingIds: string[], groupIds: string[]) {
  for (const outingId of outingIds) {
    await prisma.outings.deleteMany({ where: { id: outingId } });
  }
  for (const groupId of groupIds) {
    await prisma.groups.deleteMany({ where: { id: groupId } });
  }
  for (const userId of userIds) {
    await prisma.users.deleteMany({ where: { id: userId } });
  }
}

test("outing lifecycle: create, vote upsert, unique winner, attendance independent", { skip: !isolatedDatabase }, async () => {
  const owner = await seedUser("owner");
  const member = await seedUser("member");
  const outingIds: string[] = [];
  const groupIds: string[] = [];
  const userIds = [owner, member];

  try {
    const group = await seedOutingGroup(prisma, "Test Group", owner, [member]);
    groupIds.push(group.id);

    const create = new CreateOutingUseCase();
    const outing = await create.execute({
      title: "Friday Hang",
      created_by: owner,
      group_id: group.id,
      scheduled_at: futureSchedule(),
      vote_deadline_hours: 2,
    });
    outingIds.push(outing.id);

    assert.equal(outing.status, "draft");
    assert.equal(outing.type, "group");

    const attendance = await prisma.outing_attendance.findUnique({
      where: {
        outing_id_user_id: { outing_id: outing.id, user_id: owner },
      },
    });
    assert.equal(attendance?.status, "going");

    const options = new CreateVoteOptionUseCase();
    const a = await options.execute(owner, {
      outing_id: outing.id,
      ...manualCandidate, label: "Cafe A",
      sort_order: 0,
    });
    const b = await options.execute(owner, {
      outing_id: outing.id,
      ...manualCandidate, label: "Cafe B",
      sort_order: 1,
    });

    await assert.rejects(
      () =>
        options.execute(member, {
          outing_id: outing.id,
          ...manualCandidate, label: "Hacker Cafe",
        }),
      ForbiddenError,
    );

    const cast = new CastVoteUseCase();
    await cast.execute(outing.id, owner, a.id);

    await assert.rejects(
      () => new UpdateOutingUseCase().execute(outing.id, owner, { status: "confirmed" }),
      /venue confirmation endpoint/,
    );

    // Change vote before every eligible voter has participated (keeps poll open).
    await new ReplaceBallotUseCase().execute(outing.id, owner, [b.id]);
    const ownerVote = await prisma.outing_votes.findUnique({
      where: {
        outing_id_round_number_option_id_user_id: { outing_id: outing.id, user_id: owner, option_id: b.id, round_number: 1 },
      },
    });
    assert.equal(ownerVote?.option_id, b.id);
    assert.equal(
      await prisma.outing_votes.count({ where: { outing_id: outing.id } }),
      1,
    );

    await cast.execute(outing.id, member, a.id);
    const votes = await prisma.outing_votes.findMany({
      where: { outing_id: outing.id },
    });
    assert.equal(votes.length, 2);

    // Attendance maybe does not create votes.
    const upsertAttendance = new UpsertAttendanceUseCase();
    await upsertAttendance.execute(outing.id, member, "maybe");
    const voteCount = await prisma.outing_votes.count({
      where: { outing_id: outing.id },
    });
    assert.equal(voteCount, 2);

    // Owner + member voted → early close; currently tied so stay voting locked.
    // Cast owner to B as well for unique winner path in a fresh outing below.
  } finally {
    await cleanup(userIds, outingIds, groupIds);
  }
});

test("unique winner confirms; tie-break selects server winner; member rejected", { skip: !isolatedDatabase }, async () => {
  const owner = await seedUser("own2");
  const m1 = await seedUser("m1");
  const m2 = await seedUser("m2");
  const outingIds: string[] = [];
  const groupIds: string[] = [];
  const userIds = [owner, m1, m2];

  try {
    const group = await seedOutingGroup(prisma, "Vote Group", owner, [m1, m2]);
    groupIds.push(group.id);

    const create = new CreateOutingUseCase();
    const outing = await create.execute({
      title: "Unique Win",
      created_by: owner,
      group_id: group.id,
      scheduled_at: futureSchedule(),
      vote_deadline_hours: 2,
    });
    outingIds.push(outing.id);

    const options = new CreateVoteOptionUseCase();
    const a = await options.execute(owner, {
      outing_id: outing.id,
      ...manualCandidate, label: "Place A",
    });
    const b = await options.execute(owner, {
      outing_id: outing.id,
      ...manualCandidate, label: "Place B",
    });

    const cast = new CastVoteUseCase();
    await cast.execute(outing.id, owner, a.id);
    await cast.execute(outing.id, m1, a.id);
    await cast.execute(outing.id, m2, a.id);
    assert.equal((await prisma.outings.findUnique({ where: { id: outing.id } }))?.status, "voting");
    await endVotingRound(prisma, outing.id);
    assert.equal((await closeVotingByDeadline(outing.id))?.outcome, "confirmed");
    const confirmed = await prisma.outings.findUnique({ where: { id: outing.id } });
    assert.equal(confirmed?.status, "confirmed");
    assert.equal(confirmed?.winning_option_id, a.id);

    // Tie outing
    const tied = await create.execute({
      title: "Tie Event",
      created_by: owner,
      group_id: group.id,
      scheduled_at: futureSchedule(),
      vote_deadline_hours: 2,
    });
    outingIds.push(tied.id);
    const t1 = await options.execute(owner, {
      outing_id: tied.id,
      ...manualCandidate, label: "X",
    });
    const t2 = await options.execute(owner, {
      outing_id: tied.id,
      ...manualCandidate, label: "Y",
    });
    await cast.execute(tied.id, owner, t1.id);
    await cast.execute(tied.id, m1, t2.id);
    // Force close by deadline path after setting vote_ends_at in past
    await endVotingRound(prisma, tied.id);
    const closed = await closeVotingByDeadline(tied.id);
    assert.equal(closed?.outcome, "tie");

    await assert.rejects(
      () => new TieBreakUseCase().execute(tied.id, m1),
      ForbiddenError,
    );

    const broken = await new TieBreakUseCase().execute(tied.id, owner);
    assert.equal(broken.outcome, "confirmed");
    assert.ok(broken.winningOptionId === t1.id || broken.winningOptionId === t2.id);

    const again = await new TieBreakUseCase().execute(tied.id, owner);
    assert.equal(again.winningOptionId, broken.winningOptionId);

    // Zero votes with multiple candidates remain available for owner resolution.
    const empty = await create.execute({
      title: "No Votes",
      created_by: owner,
      group_id: group.id,
      scheduled_at: futureSchedule(),
      vote_deadline_hours: 2,
    });
    outingIds.push(empty.id);
    await options.execute(owner, { outing_id: empty.id, ...manualCandidate, label: "Z" });
    await options.execute(owner, { outing_id: empty.id, ...manualCandidate, label: "W" });
    await endVotingRound(prisma, empty.id);
    const noVotes = await closeVotingByDeadline(empty.id);
    assert.equal(noVotes?.outcome, "tie");
    const row = await prisma.outings.findUnique({ where: { id: empty.id } });
    assert.equal(row?.status, "voting");
    assert.equal(noVotes?.outing.vote_close_reason, "zero_votes");
  } finally {
    await cleanup(userIds, outingIds, groupIds);
  }
});

test("fixed-venue special events can start with chat", { skip: !isolatedDatabase }, async () => {
  const owner = await seedUser("spec");
  const invitee = await seedUser("invitee");
  let outingId: string | undefined;
  try {
    const outing = await new CreateOutingUseCase().execute({
      title: "Birthday",
      created_by: owner,
      occasion: "birthday",
      scheduled_at: new Date(Date.now() + 86400000),
      vote_deadline_hours: 2,
      location_name: "Birthday venue",
      location_latitude: 30, location_longitude: 31, guest_user_ids: [invitee],
    });
    outingId = outing.id;
    assert.equal(outing.type, "special_event");
    assert.equal(outing.status, "confirmed");

    const message = await prisma.chat_messages.create({
      data: {
        outing_id: outing.id,
        sender_id: owner,
        client_message_id: randomUUID(),
        text: "hello special event chat",
      },
    });
    assert.ok(message.id);

  } finally {
    if (outingId) await prisma.outings.delete({ where: { id: outingId } });
    await prisma.users.deleteMany({ where: { id: { in: [owner, invitee] } } });
    await prisma.$disconnect();
  }
});
