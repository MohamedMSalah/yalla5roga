import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { PrismaClient } from "@prisma/client";
import { Client } from "pg";
import { withUserTransaction } from "../src/config/user-transaction.js";

// Dedicated, newly initialized loopback cluster only. No provider credentials.
test("RLS owner, nested, participant, revocation and pooled context boundaries", {
  skip: process.env.YALLA_RLS_FIXTURE !== "1",
}, async () => {
  const url = new URL(process.env.YALLA_TEST_DATABASE_URL!);
  assert.equal(url.hostname, "127.0.0.1");
  assert.equal(url.pathname, "/yalla_test_rls");
  const admin = new Client({ connectionString: url.href });
  await admin.connect();
  const script = await readFile(new URL("../../database/security/rls-rehearsal.sql", import.meta.url), "utf8");
  const db = new PrismaClient({datasourceUrl:url.href + "&connection_limit=2"});
  try {
    // Minimal synthetic schema. Never assume this validates production triggers.
    const names = [...script.matchAll(/'([a-z_]+)'/g)].map(m=>m[1]!);
    const tables = new Set(names.filter(n => n.includes("_") || n === "notifications"));
    for (const name of tables) {
      await admin.query(`CREATE TABLE public."${name}" (
        id text PRIMARY KEY, user_id text, owner_user_id text, participant_id text,
        participation_status text, draft_id text, outing_id text, meetup_session_id text,
        status text, deleted_at timestamp)`);
    }
    await admin.query(script);
    await admin.query(`
      INSERT INTO saved_locations(id,user_id) VALUES ('a','owner'),('b','outsider');
      INSERT INTO outing_drafts(id,user_id) VALUES ('draft','owner');
      INSERT INTO outing_draft_guests(id,draft_id,user_id) VALUES ('guest','draft','outsider');
      INSERT INTO outing_participants(id,user_id,outing_id,status) VALUES ('p','owner','o','accepted');
      INSERT INTO chat_messages(id,outing_id) VALUES ('message','o');
      INSERT INTO meetup_participants(id,user_id,participation_status) VALUES ('p','owner','accepted');
      INSERT INTO meetup_travel_estimates(id,participant_id) VALUES ('eta','p');
    `);
    const inspect = (uid: string) => withUserTransaction(db,uid,async tx=>{
      await tx.$executeRaw`SET LOCAL ROLE yalla_runtime`;
      const [row] = await tx.$queryRaw<Array<{user_id:string; drafts:number; messages:number; estimates:number}>>`
        SELECT user_id, (SELECT count(*)::int FROM outing_draft_guests) drafts,
        (SELECT count(*)::int FROM chat_messages) messages, (SELECT count(*)::int FROM meetup_travel_estimates) estimates
        FROM saved_locations`;
      assert.equal(row?.user_id,uid);
      assert.equal(row.drafts,uid === "owner" ? 1 : 0);
      return row;
    });
    await Promise.all(Array.from({length:20},async (_,i)=>{
      const row = await inspect(i%2 ? "owner":"outsider");
      assert.equal(row.messages,i%2);
      assert.equal(row.estimates,i%2);
    }));
    await assert.rejects(withUserTransaction(db,"",async ()=>true));
    await assert.rejects(withUserTransaction(db,"owner",async tx=>{
      await tx.$executeRaw`SET LOCAL ROLE yalla_runtime`;
      await tx.$executeRaw`UPDATE saved_locations SET user_id='outsider' WHERE id='a'`;
    }),/row-level security/);
    await db.$transaction(async tx=>{
      await tx.$executeRaw`SET LOCAL ROLE yalla_runtime`;
      assert.deepEqual(await tx.$queryRaw`SELECT id FROM saved_locations`,[]);
      assert.equal(await tx.$executeRaw`DELETE FROM saved_locations`,0);
    });
    await admin.query("UPDATE outing_participants SET status='revoked'; UPDATE meetup_participants SET participation_status='removed'");
    const removed = await inspect("owner");
    assert.equal(removed.messages,0);
    assert.equal(removed.estimates,0);
  } finally {
    await db.$disconnect();
    await admin.end();
  }
});
