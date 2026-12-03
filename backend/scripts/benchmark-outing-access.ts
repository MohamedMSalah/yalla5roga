import { isolatedDatabase } from "../tests/support/isolated-database.js";
import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { performance } from "node:perf_hooks";
import { prisma } from "../src/config/database.js";
import { requestContext, type RequestContext } from "../src/monitoring/context.js";
import { hasOutingAccess } from "../src/services/outings/outing-access.js";
import { readOuting } from "../src/services/outings/outing-v2.js";
import { CreateOutingUseCase } from "../src/usecases/outings/create-outing.usecase.js";
import { GetOutingUseCase } from "../src/usecases/outings/get-outing.usecase.js";
import { futureSchedule, seedOutingGroup } from "../tests/support/outing-v2-fixtures.js";

if (!isolatedDatabase || process.env.OBSERVABILITY_ENABLED === "0") {
  throw new Error("Configure an isolated PostgreSQL test database and enable instrumentation");
}
const uid = randomUUID();
const owner = randomUUID();
let group: string | undefined;
let outing: string | undefined;
const reads = new GetOutingUseCase();
const samples = 200;

try {
  await prisma.users.createMany({ data: [uid, owner].map((id, i) =>
    ({ id, name: "Benchmark fixture", phone: `+201${i}${randomInt(10000000, 99999999)}` })) });
  group = (await seedOutingGroup(prisma, "Benchmark fixture", owner, [uid])).id;
  outing = (await new CreateOutingUseCase().execute({
    title: "Benchmark fixture", group_id: group, created_by: owner,
    scheduled_at: futureSchedule(), vote_deadline_hours: 2,
  })).id;
  const id = outing;

  // Compare refetching a V2 projection after authorization to the current handler.
  const before = async () => {
    const row = await prisma.outings.findUniqueOrThrow({ where: { id } });
    assert.ok(await hasOutingAccess(row, uid));
    const outing = await readOuting(id);
    assert.ok(outing);
    return outing;
  };
  const after = () => reads.execute(id, uid);
  const measure = async (read: typeof before) => {
    const context: RequestContext = {
      requestId: randomUUID(), active: true, dbCalls: 0, dbMs: 0, dbErrors: 0, dbSlow: 0, dbOperations: new Map(),
    };
    const started = performance.now();
    const row = await requestContext.run(context, read);
    assert.equal(row.id, id);
    return { elapsedMs: performance.now() - started, dbCalls: context.dbCalls, dbMs: context.dbMs };
  };
  const [base, improved] = await Promise.all([before(), after()]);
  assert.deepEqual(improved, base);
  for (let i = 0; i < 25; i++) {
    await measure(before);
    await measure(after);
  }
  type Sample = Awaited<ReturnType<typeof measure>>;
  const sample: [Sample[],Sample[]] = [[],[]];
  for (let i = 0; i < samples; i++) {
    if (i % 2 === 0) {
      sample[0].push(await measure(before));
      sample[1].push(await measure(after));
    } else {
      sample[1].push(await measure(after));
      sample[0].push(await measure(before));
    }
  }
  const rounded = (value: number) => Number(value.toFixed(3));
  console.log(JSON.stringify(sample.map((rows, i) => {
    const sorted = rows.map(row => row.elapsedMs).sort((a, b) => a - b);
    return {
      variant: i === 0 ? "V2 access and refetch" : "V2 direct projection",
      samples,
      p50: rounded(sorted[Math.ceil(samples * 0.5) - 1]!),
      p95: rounded(sorted[Math.ceil(samples * 0.95) - 1]!),
      p99: rounded(sorted[Math.ceil(samples * 0.99) - 1]!),
      prismaOperationsPerRead: rows.reduce((sum, row) => sum + row.dbCalls, 0) / samples,
      meanPrismaOperationSumMs: rounded(rows.reduce((sum, row) => sum + row.dbMs, 0) / samples),
    };
  }), null, 2));
} finally {
  if (outing) await prisma.outings.deleteMany({ where: { id: outing } });
  if (group) await prisma.groups.deleteMany({ where: { id: group } });
  await prisma.users.deleteMany({ where: { id: { in: [uid, owner] } } });
  await prisma.$disconnect();
}
