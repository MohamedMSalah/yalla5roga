import { test } from "node:test";
import assert from "node:assert/strict";
import { isolatedDatabase } from "./support/isolated-database.js";
import { prisma } from "../src/config/database.js";
import { compactDiscovery } from "../src/services/places/compact-discovery.js";

const enabled = isolatedDatabase &&
  URL.parse(process.env.YALLA_TEST_DATABASE_URL ?? "")?.pathname === "/yalla_test_api_retention";

test("nearby deltas follow a real row through edits, movement, policy, closure and deletion",
  {skip: !enabled}, async () => {
    const rollback = new Error("roll back isolated delta");
    try {
      await assert.rejects(prisma.$transaction(async tx => {
        const [start,far] = await tx.$queryRaw<Array<{id:string;latitude:number;longitude:number}>>`
          SELECT DISTINCT ON (a.governorate_id) p.id,p.latitude::float8,p.longitude::float8
          FROM discoverable_places p JOIN areas a ON a.id=p.area_id
          ORDER BY a.governorate_id,p.id LIMIT 2`;
        assert.ok(start && far);
        const read = async (cursor?:string) => {
          const page = await compactDiscovery({mode:"nearby",radius:250,limit:5000,
            center:[start.latitude,start.longitude],cursor},tx);
          if (!("cursor" in page)) throw new Error("unexpected page");
          return page;
        };
        const base = await read();
        assert.ok(base.reset && !base.limited);
        const [created] = await tx.$queryRaw<{id:string}[]>`INSERT INTO places
          (area_id,name,normalized_name,category_id,latitude,longitude,publication_status,eligibility_status,operational_status)
          SELECT area_id,name,normalized_name,'cafes',latitude,longitude,'published','eligible','open'
          FROM places WHERE id=${start.id}::uuid RETURNING id`;
        const id=created!.id;
        const added=await read(base.cursor);
        assert.ok(!added.reset && added.rows.some(r=>r.id===id));
        assert.deepEqual((await read(base.cursor)).rows,added.rows);
        await tx.$executeRaw`UPDATE places SET name='Updated',category_id='restaurants',
          brand_id=(SELECT id FROM brands WHERE is_active LIMIT 1) WHERE id=${id}::uuid`;
        const edited=await read(added.cursor);
        const row=edited.rows.find(r=>r.id===id)!;
        assert.ok(row.brand_id && row.name==="Updated" && row.category_id==="restaurants");
        const move = (to:string)=>tx.$executeRaw`UPDATE places p SET area_id=t.area_id,latitude=t.latitude,longitude=t.longitude
          FROM places t WHERE p.id=${id}::uuid AND t.id=${to}::uuid`;
        await move(far.id);
        const out=await read(edited.cursor);
        assert.ok(out.removed.includes(id));
        await move(start.id);
        const back=await read(out.cursor);
        assert.ok(back.rows.some(r=>r.id===id));
        await tx.$executeRaw`UPDATE places SET publication_status='review',eligibility_status='review_pending' WHERE id=${id}::uuid`;
        const hidden=await read(back.cursor);
        assert.ok(hidden.removed.includes(id));
        await tx.$executeRaw`UPDATE places SET publication_status='published',eligibility_status='eligible' WHERE id=${id}::uuid`;
        const visible=await read(hidden.cursor);
        assert.ok(visible.rows.some(r=>r.id===id));
        await tx.$executeRaw`UPDATE places SET publication_status='archived',operational_status='permanently_closed' WHERE id=${id}::uuid`;
        assert.ok((await read(visible.cursor)).removed.includes(id));
        await tx.$executeRaw`DELETE FROM places WHERE id=${id}::uuid`;
        assert.ok((await read(visible.cursor)).removed.includes(id));
        throw rollback;
      }, {timeout:60000}),e=>e===rollback);
    } finally {
      await prisma.$disconnect();
    }
  });
