import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { isolatedDatabase } from "./support/isolated-database.js";
import { prisma } from "../src/config/database.js";
import { personalDiscovery } from "../src/services/places/compact-discovery.js";

const enabled = isolatedDatabase &&
  URL.parse(process.env.YALLA_TEST_DATABASE_URL ?? "")?.pathname === "/yalla_test_api_retention";

test("past participation, verified arrivals, suppression and revocation reconcile by owner",
  { skip: !enabled }, async () => {
    const rollback = new Error("rollback disposable history");
    try {
      await assert.rejects(prisma.$transaction(async tx => {
        const uid = "history-" + randomUUID();
        const [venue] = await tx.$queryRaw<{id:string}[]>`SELECT id FROM discoverable_places
          WHERE operational_status IN ('open','unknown') ORDER BY id LIMIT 1`;
        assert.ok(venue);
        const id = randomUUID(), creator = "creator-" + randomUUID();
        await tx.$executeRaw`INSERT INTO users(id,name,phone) VALUES (${uid},'History fixture','+12025550189'),(${creator},'Creator fixture','+12025550188')`;
        await tx.$executeRaw`INSERT INTO outings(id,created_by,title,outing_type,occasion,status,scheduled_at,selected_place_id)
          VALUES (${id}::uuid,${creator},'History fixture','special_event','none','past',now()-interval '2 days',${venue.id}::uuid)`;
        await tx.$executeRaw`INSERT INTO outing_participants(outing_id,user_id,participation_source,status)
          VALUES (${id}::uuid,${uid},'explicit_invitation','accepted')`;
        const read = (cursor?:string) => personalDiscovery(uid,cursor,tx);
        const first = await read();
        assert.equal(first.rows.length,1);
        assert.equal(first.rows[0]!.visited,false);
        assert.equal(first.rows[0]!.available,true);
        assert.equal((await read(first.cursor)).rows.length,0);
        await tx.$executeRaw`INSERT INTO saved_places(user_id,place_id) VALUES (${uid},${venue.id}::uuid)`;
        await tx.$executeRaw`UPDATE outings SET status='confirmed',location_name='History fixture',scheduled_at=now()+interval '1 day' WHERE id=${id}::uuid`;
        const active = (await read(first.cursor)).rows[0]!;
        assert.ok(active.saved && active.upcoming && !active.outing && !active.visited);
        await tx.$executeRaw`DELETE FROM saved_places WHERE user_id=${uid}`;
        await tx.$executeRaw`UPDATE outings SET status='past',scheduled_at=now()-interval '2 days' WHERE id=${id}::uuid`;
        const other = await personalDiscovery(uid+"-other",first.cursor,tx);
        assert.ok(other.reset && !other.rows.length);
        await tx.$executeRaw`INSERT INTO outing_arrivals(outing_id,user_id,arrived_at,verification_method)
          VALUES (${id}::uuid,${uid},now()-interval '2 days','approved_manual')`;
        const arrived = await read(first.cursor);
        assert.equal(arrived.rows[0]!.visited,true);
        await tx.$executeRaw`INSERT INTO place_suppressions(country_id,place_id,reason,policy_version,evidence)
          SELECT country_id,${venue.id}::uuid,'history_fixture',version,'{}'::jsonb FROM place_eligibility_policies WHERE is_active LIMIT 1`;
        const hidden = await read(arrived.cursor);
        assert.equal(hidden.rows[0]!.available,false);
        assert.equal(hidden.rows[0]!.name,null);
        assert.equal(hidden.rows[0]!.visited,true);
        await tx.$executeRaw`UPDATE outing_participants SET status='revoked' WHERE outing_id=${id}::uuid AND user_id=${uid}`;
        assert.deepEqual((await read(hidden.cursor)).removed,[venue.id]);
        throw rollback;
      }, {timeout:15000}), (error:unknown) => error === rollback);
    } finally {
      await prisma.$disconnect();
    }
  });
