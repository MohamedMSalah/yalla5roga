import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import test from "node:test";
import { PrismaClient } from "@prisma/client";
import { CreateOutingUseCase } from "../src/usecases/outings/create-outing.usecase.js";
import { ReplaceBallotUseCase, TieBreakUseCase } from "../src/usecases/outings/voting.usecase.js";
import { closeVotingByDeadline } from "../src/services/outings/vote-resolution.js";
import { hasOutingAccess } from "../src/services/outings/outing-access.js";
import { createOutingBodySchema } from "../src/validators/outings/outing.validator.js";
import { cleanupOutingCatalogPlace, endVotingRound, futureSchedule, seedOutingCatalogPlace, seedOutingGroup } from "./support/outing-v2-fixtures.js";

test("initial candidates publish atomically and a concurrent replay returns the same outing", { skip: !isolatedDatabase }, async () => {
  const prisma = new PrismaClient();
  const owner = `map-${randomUUID()}`;
  const useCase = new CreateOutingUseCase();
  let groupId: string | undefined;
  await prisma.users.create({
    data: { id: owner, name: "Map Test", phone: `+2015${randomInt(10000000, 99999999)}` },
  });
  try {
    const group = await seedOutingGroup(prisma, "Map Test", owner);
    groupId = group.id;
    const catalog = await seedOutingCatalogPlace(prisma, "Catalog Test");
    try {
      const body = createOutingBodySchema.parse({
        title: "Map Test",
        group_id: group.id,
        create_request_key: randomUUID(),
        vote_deadline_hours: 3,
        scheduled_at: futureSchedule(),
        initial_vote_options: [
          { place_id: catalog.id, label: catalog.name, latitude: null, longitude: null, sort_order: 20 },
          { label: "Lobby", latitude: 0, longitude: 0, category_id: "parks", address: "North entrance" },
          { label: "Rooftop", latitude: 0, longitude: 0, category_id: "cafes", address: "Level three" },
        ],
      });
      const input = { ...body, created_by: owner };
      const [first, replay] = await Promise.all([useCase.execute(input), useCase.execute(input)]);
      assert.equal(first.id, replay.id);
      assert.equal(first.status, "voting");
      const options = await prisma.outing_vote_options.findMany({
        where: { outing_id: first.id },
        orderBy: { sort_order: "asc" },
      });
      assert.deepEqual(options.map((row) => row.snapshot_name), ["Catalog Test", "Lobby", "Rooftop"]);
      assert.deepEqual(options.map((row) => row.sort_order), [0, 1, 2]);
      assert.equal(options[0]?.place_id, catalog.id);
      assert.equal(options[0]?.latitude, catalog.latitude);
      assert.equal(options[1]?.latitude, 0);
      assert.equal(options[1]?.category_id, "parks");
      assert.equal(options[1]?.snapshot_address, "North entrance");
      assert.equal(await prisma.outing_attendance.count({ where: { outing_id: first.id } }), 1);

      await assert.rejects(useCase.execute({
        ...input,
        initial_vote_options: [{ label: " Lobby ", latitude: 0, longitude: 0 },
          { label: "lobby", latitude: 0, longitude: 0 }],
      }), /Duplicate initial option/);

      const ballot = await new ReplaceBallotUseCase().execute(first.id, owner, [options[1]!.id, options[2]!.id]);
      assert.equal(ballot.votes.length, 2);
      await endVotingRound(prisma, first.id);
      const closed = await closeVotingByDeadline(first.id);
      assert.equal(closed?.outcome, "tie");
      const resolution = await new TieBreakUseCase().execute(first.id, owner);
      assert.equal(resolution.outcome, "confirmed");
      const winningOption = options.find((option) => option.id === resolution.winningOptionId)!;
      assert.equal(resolution.outing.location_place_id, null);
      assert.equal(resolution.outing.location_category_id, winningOption.category_id);
      assert.equal(resolution.outing.location_address, winningOption.snapshot_address);
      assert.equal(resolution.outing.location_latitude, 0);
      assert.equal(resolution.outing.location_longitude, 0);
      assert.equal(await hasOutingAccess(resolution.outing, owner), true);
      assert.equal(await hasOutingAccess(resolution.outing, "unrelated-user"), false);

      const brokenKey = randomUUID();
      await assert.rejects(useCase.execute({
        ...input,
        create_request_key: brokenKey,
        initial_vote_options: [{ label: "Valid" }, { label: "Missing", place_id: randomUUID() }],
      }));
      assert.equal(await prisma.outings.count({
        where: { created_by: owner, create_request_key: brokenKey },
      }), 0);
    } finally {
      await prisma.outings.deleteMany({ where: { created_by: owner } });
      await cleanupOutingCatalogPlace(prisma, catalog);
    }
  } finally {
    if (groupId) await prisma.groups.delete({ where: { id: groupId } });
    await prisma.users.delete({ where: { id: owner } });
    await prisma.$disconnect();
  }
});
