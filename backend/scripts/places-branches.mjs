// Only the disposable Egyptian replay may be changed. Do not create a place or merge IDs here.
import { normalizedName } from "../src/services/places/import-normalization.ts";
import { resolveBrand } from "../src/services/places/brand-resolution.ts";

const target = "postgresql://fixture@127.0.0.1:15469/yalla_test_compact?sslmode=disable";
if (process.env.DATABASE_URL !== target || process.env.DIRECT_URL !== target || process.env.NODE_ENV !== "test")
  throw Error("isolated compact fixture only");
const { prisma } = await import("../src/config/database.ts");
try {
  await prisma.$transaction(async tx => {
    const [target] = await tx.$queryRaw`SELECT current_database() db,host(inet_server_addr()) ip,
      inet_server_port() port,(SELECT count(*) FROM compact_audit.observations) n`;
    if (target.db !== "yalla_test_compact" || target.ip !== "127.0.0.1" || target.port !== 15469 || target.n !== 625420n)
      throw Error("unexpected source or server");
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('places-brand-resolution'))`;
    await tx.$executeRaw`CREATE TABLE IF NOT EXISTS compact_audit.branch_links (
      place_id uuid PRIMARY KEY REFERENCES places(id), brand_id uuid NOT NULL REFERENCES brands(id),
      basis text NOT NULL, linked_at timestamptz DEFAULT now())`;
    const rows = await tx.$queryRaw`SELECT p.id,p.name,p.name_en,p.name_ar,p.brand_id,
      g.country_id,c.category_group_id, p.manually_managed,
      array_remove(array_agg(distinct o.brand),null) AS evidence
      FROM places p JOIN discoverable_places d ON d.id=p.id JOIN areas a ON a.id=p.area_id
      JOIN governorates g ON g.id=a.governorate_id JOIN place_categories c ON c.id=p.category_id
      LEFT JOIN place_sources s ON s.place_id=p.id
      LEFT JOIN compact_audit.observations o ON o.provider=s.source_id AND o.id=s.object_type||':'||s.external_id
        AND o.decision='eligible'
      GROUP BY p.id,g.country_id,c.category_group_id ORDER BY p.id`;
    const groups = new Map();
    for (const row of rows) {
      const names = [row.name,row.name_en,row.name_ar].filter(Boolean).map(normalizedName);
      const brand = row.evidence[0];
      if (row.evidence.length > 1 || (brand && (brand.length>100 || !names.includes(normalizedName(brand))))) continue;
      const key = normalizedName(brand || row.name);
      if (key.length < 3) continue;
      const group = [row.country_id,row.category_group_id,key].join("/");
      if (!groups.has(group)) groups.set(group, []);
      groups.get(group).push(row);
    }
    let added = 0;
    for (const group of groups.values()) {
      if (group.length < 2 || !group.some(p => !p.brand_id && !p.manually_managed)) continue;
      const explicit = group.filter(p=>p.evidence.length);
      const evidence = explicit.length >= 2 ? {name: explicit[0].evidence[0],aliases:[]} : null;
      const first = group[0];
      const country = first.country_id;
      const conflicts = [];
      const resolve = dryRun => resolveBrand(tx, country, evidence, async code=>{conflicts.push(code);},
        [explicit[0]?.evidence[0] || first.name], {dryRun});
      const candidate = await resolve(true);
      if (!candidate || conflicts.length || group.some(p=>p.brand_id && p.brand_id !== candidate)) continue;
      // Group membership is only a search hint. Each physical branch needs its own source evidence.
      if (!explicit.length || (!evidence && !group.some(p=>p.brand_id === candidate))) continue;
      const ids = group.map(p=>p.id);
      const separated = await tx.$queryRaw`SELECT p.id FROM places p WHERE p.id=ANY(${ids}::uuid[])
        AND NOT EXISTS (SELECT FROM places q WHERE q.id<>p.id AND
          (q.id=ANY(${ids}::uuid[]) OR q.brand_id::text=${candidate})
          AND ST_DWithin(p.location::geography,q.location::geography,100))`;
      if (separated.length<2 || (evidence && separated.filter(s=>explicit.some(p=>p.id===s.id)).length<2)) continue;
      const id = await resolve(false);
      if (!id || conflicts.length) throw Error("brand changed during reconciliation");
      const supported = new Set(explicit.map(p => p.id));
      for (const p of separated) {
        if (!supported.has(p.id)) continue;
        const n = await tx.$executeRaw`UPDATE places SET brand_id=${id}::uuid, updated_at=now()
          WHERE id=${p.id}::uuid AND brand_id IS NULL AND NOT manually_managed`;
        if (!n) continue;
        const basis = "source_brand_and_name";
        await tx.$executeRaw`INSERT INTO compact_audit.branch_links(place_id,brand_id,basis)
          VALUES(${p.id}::uuid,${id}::uuid,${basis})`;
        added++;
      }
    }
    console.log({ added });
  }, {timeout: 240000});
} finally { await prisma.$disconnect(); }
