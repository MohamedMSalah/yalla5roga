import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { encodeChangeCursor, type ChangeCursor, type CompactChangeCursor } from "../../services/places/catalog-cursor.js";
import { ratingStatistics } from "../../repositories/places/place-rating-statistics.repository.js";
import { CatalogDatasource } from "./catalog.datasource.js";
import {
  compactCatalogEntries, compactCatalogSchemaVersion, projectCompactCatalog, readCatalogRatingPrior,
  type CompactCatalogEntry,
} from "./catalog-compact.datasource.js";

type Kind = "brand" | "category" | "place" | "vibe";
type Entry = { kind: Kind; id: string };
const inactiveDependency = new Set(["country","governorate","area","category_group","category","vibe","brand"]);

async function project(tx: Prisma.TransactionClient, entries: Entry[]) {
  const catalog = new CatalogDatasource(tx);
  const ids = (kind: Kind) => entries.filter(row => row.kind === kind).map(row => row.id);
  const brandIds = ids("brand");
  const categoryIds = ids("category");
  const vibeIds = ids("vibe");
  const [places, brands, categories, vibes] = await Promise.all([
    catalog.byIds(ids("place")),
    brandIds.length ? tx.brands.findMany({ where: { id: { in: brandIds }, is_active: true, brand_markets_via_brand_id: {
      some: { is_active: true, countries_ref: { is_active: true } },
    } }, select: { id: true, name: true } }) : [],
    categoryIds.length ? tx.place_categories.findMany({ where: { id: { in: categoryIds }, is_active: true, category_groups_ref: { is_active: true } } }) : [],
    vibeIds.length ? tx.vibes.findMany({ where: { id: { in: vibeIds }, is_active: true } }) : [],
  ]);
  const records = new Map<string, unknown>([
    ...places.map(({ rating_row, ...p }) => [`place:${p.id}`, { ...p, rating_statistics: ratingStatistics(rating_row) }] as const),
    ...brands.map(p => [`brand:${p.id}`, p] as const),
    ...categories.map(({ icon_key, category_group_id, ...p }) => [
      `category:${p.id}`, { ...p, icon: icon_key, group_id: category_group_id },
    ] as const),
    ...vibes.map(({ icon_key, ...p }) => [`vibe:${p.id}`, { ...p, icon: icon_key ?? "" }] as const),
  ]);
  return entries.map(({ kind, id }) => ({ kind, id, record: records.get(`${kind}:${id}`) ?? null }));
}

export async function readCatalogChanges(cursor: ChangeCursor | "legacy" | null, limit: number) {
  return prisma.$transaction(async (tx) => {
    const state = await tx.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
    const generation = state.generation_id;
    const head = { generation, revision: state.revision.toString() };
    const bootstrap = { ...head, kind: "", id: "" } satisfies ChangeCursor;
    const restart = {
      changes: [], cursor: encodeChangeCursor(bootstrap), has_more: true, generation, reset_required: true,
    };
    if (cursor === "legacy" || (cursor && (cursor.generation !== generation || BigInt(cursor.revision) > state.revision))) {
      return restart;
    }
    const current = cursor ?? bootstrap;
    if ("kind" in current && "id" in current) {
      const page = await tx.$queryRaw<Entry[]>`
        SELECT kind,id FROM (
          SELECT 'place'::text AS kind,id::text AS id FROM discoverable_places
          UNION ALL
          SELECT 'brand',b.id::text FROM brands b WHERE b.is_active AND EXISTS (
            SELECT FROM brand_markets m JOIN countries c ON c.id=m.country_id
            WHERE m.brand_id=b.id AND m.is_active AND c.is_active
          )
          UNION ALL
          SELECT 'category',p.id FROM place_categories p JOIN category_groups g ON g.id=p.category_group_id
            WHERE p.is_active AND g.is_active
          UNION ALL
          SELECT 'vibe',id FROM vibes WHERE is_active
        ) entries
        WHERE (kind,id) > (${current.kind},${current.id})
        ORDER BY kind,id LIMIT ${limit + 1}`;
      const entries = page.slice(0, limit);
      const last = entries.at(-1);
      const next = page.length > limit && last ? { ...current, ...last } : { generation, revision: current.revision };
      return {
        changes: await project(tx, entries), cursor: encodeChangeCursor(next),
        has_more: page.length > limit || BigInt(current.revision) < state.revision,
        generation, reset_required: false,
      };
    }

    // Only completed cursors can match the head. A bootstrap page at this
    // revision still has records to deliver, so handle it above.
    if (BigInt(current.revision) === state.revision) {
      return { changes: [], cursor: encodeChangeCursor(head), has_more: false, generation, reset_required: false };
    }
    const rows = await tx.catalog_changes.findMany({
      where: { generation_id: generation, revision: { gt: BigInt(current.revision) } },
      select: { entity_type: true, entity_id: true, revision: true },
      orderBy: [{ revision: "asc" }, { id: "asc" }],
      take: limit + 1,
    });
    const page = rows.slice(0, limit);
    // A shared definition can change catalog records beyond this page. A deleted
    // image also has no remaining row to identify its parent venue.
    if (page.some(row => inactiveDependency.has(row.entity_type))) return restart;
    const imageIds = page.filter(row => row.entity_type === "image").map(row => row.entity_id);
    const images = imageIds.length ? await tx.place_images.findMany({ where: { id: { in: imageIds } },
      select: { id: true, place_id: true } }) : [];
    const imagePlaces = new Map(images.map(i => [i.id,i.place_id]));
    if (imageIds.some(id => !imagePlaces.has(id))) return restart;
    const placeIds = [...new Set(page.map(row => row.entity_type === "image"
      ? imagePlaces.get(row.entity_id) : row.entity_id).filter((id): id is string => id !== undefined))];
    const has_more = rows.length > limit;
    const checkpoint = has_more ? page.at(-1)?.revision.toString() ?? current.revision : head.revision;
    return {
      changes: await project(tx, placeIds.map(id => ({ kind: "place", id }))),
      cursor: encodeChangeCursor({ generation, revision: checkpoint }), has_more, generation, reset_required: false,
    };
  }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}

export async function readCompactCatalogChanges(cursor: CompactChangeCursor | "legacy" | null, limit: number) {
  return prisma.$transaction(async tx => {
    const state = await tx.catalog_state.findUniqueOrThrow({ where: { catalog_key: "places" } });
    const generation = state.generation_id;
    const head = { generation, revision: state.revision.toString() };
    const bootstrap = { ...head, kind: "", id: "", format: "compact" } satisfies CompactChangeCursor;
    const common = {
      generation, schema_version: compactCatalogSchemaVersion, rating_prior: await readCatalogRatingPrior(tx, head),
    };
    const restart = {
      ...common, revision: head.revision,
      changes: [], cursor: encodeChangeCursor(bootstrap), has_more: true, reset_required: true,
    };
    if (cursor === "legacy" || (cursor && (cursor.generation !== generation || BigInt(cursor.revision) > state.revision))) {
      return restart;
    }
    const current = cursor ?? bootstrap;
    if ("kind" in current) {
      const entries = await compactCatalogEntries(tx, current, limit + 1);
      const page = entries.slice(0, limit);
      const last = page.at(-1);
      const next = entries.length > limit && last ? { ...current, ...last } : { generation, revision: current.revision };
      return {
        ...common, revision: next.revision,
        changes: await projectCompactCatalog(tx, page, head.revision), cursor: encodeChangeCursor(next),
        has_more: entries.length > limit || BigInt(current.revision) < state.revision,
        reset_required: false,
      };
    }

    const previous = BigInt(current.revision);
    if (previous === state.revision) {
      return { ...common, revision: head.revision, changes: [], cursor: encodeChangeCursor(head),
        has_more: false, reset_required: false };
    }
    const rows = await tx.catalog_changes.findMany({
      where: { generation_id: generation, revision: { gt: previous } },
      select: { entity_type: true, entity_id: true, revision: true },
      orderBy: [{ revision: "asc" }, { id: "asc" }],
      take: limit + 1,
    });
    const page = rows.slice(0, limit);
    // The generation may still match when older change rows have been pruned.
    const end = page.at(-1)?.revision ?? previous;
    const has_more = rows.length > limit;
    if (end - previous !== BigInt(page.length) ||
        page.some((row, index) => row.revision !== previous + BigInt(index + 1)) ||
        !has_more && end !== state.revision) {
      return restart;
    }
    const oldImageIds = page.filter(row => row.entity_type === "image").map(row => row.entity_id);
    const oldImages = oldImageIds.length ? await tx.place_images.findMany({
      where: { id: { in: oldImageIds } }, select: { id: true, place_id: true },
    }) : [];
    const parentIds = new Map(oldImages.map(({ id, place_id }) => [id, place_id]));
    if (oldImageIds.some(id => !parentIds.has(id))) return restart;
    const entries = new Map<string, CompactCatalogEntry>();
    for (const row of page) {
      const type = row.entity_type;
      // Opening hours are detail-only. The cursor still advances over them.
      if (type === "opening_hours") continue;
      const kind = type === "rating" || type === "budget" || type === "image" ? "place" : type;
      const id = type === "image" ? parentIds.get(row.entity_id)! : row.entity_id;
      entries.set(`${kind}:${id}`, { kind, id });
    }
    const next = { generation, revision: end.toString() };
    return {
      ...common, revision: next.revision,
      changes: await projectCompactCatalog(tx, [...entries.values()], head.revision),
      cursor: encodeChangeCursor(next), has_more, reset_required: false,
    };
  }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}
