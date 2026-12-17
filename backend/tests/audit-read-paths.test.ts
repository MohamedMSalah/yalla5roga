import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { test } from "node:test";
import { channel } from "node:diagnostics_channel";
import { prisma } from "../src/config/database.js";
import { LocationPrivacyRepository } from "../src/repositories/users/location-privacy.repository.js";
import { readCatalogChanges, readCompactCatalogChanges } from "../src/datasources/places/catalog-changes.datasource.js";
import { encodeChangeCursor } from "../src/services/places/catalog-cursor.js";

test("current catalog head needs no delta or projection reads in either format", { skip: !isolatedDatabase }, async () => {
  const state = await prisma.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
  const head = { generation: state.generation_id, revision: String(state.revision) };
  const timings = channel("yalla.prisma.timing");
  const calls: string[] = [];
  const listen = (event: unknown) => calls.push((event as {operation:string}).operation);
  await readCompactCatalogChanges(head, 1); // warm the revision-scoped rating prior
  timings.subscribe(listen);
  try {
    for (const read of [readCatalogChanges, readCompactCatalogChanges]) {
      calls.length = 0;
      const result = await read(head, 1);
      assert.deepEqual(result.changes, []);
      assert.equal(result.cursor, encodeChangeCursor(head));
      assert.equal(result.has_more, false);
      assert.equal(result.reset_required, false);
      assert.deepEqual(calls, ["catalog_state.findUniqueOrThrow"]);
      assert.equal((await read({ ...head, revision: (state.revision + 1n).toString() }, 1)).reset_required, true);
    }
    calls.length = 0;
    const page = await readCatalogChanges(null, 1);
    assert.equal(page.changes.length, 1);
    assert.equal(calls.length, 3);
  } finally {
    timings.unsubscribe(listen);
  }
});

test("location owner check retains its shared lock and requires a writable transaction", { skip: !isolatedDatabase }, async () => {
  const repo = new LocationPrivacyRepository();
  await assert.rejects(repo.transaction(async tx => {
    await tx.$executeRaw`SET TRANSACTION READ ONLY`;
    return repo.lockUsers(tx, ["absent-fixture"]);
  }), (error: any) => error.code === "P2010" && error.meta?.code === "25006");
  assert.deepEqual(await repo.transaction(tx => repo.lockUsers(tx, ["absent-fixture"])), []);
});
