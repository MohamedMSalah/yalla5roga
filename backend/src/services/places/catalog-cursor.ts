import { createHash } from "node:crypto";
import { z } from "zod";
import type { CatalogQuery } from "../../validators/places/catalog.validator.js";
import { ValidationError } from "../../utils/errors.js";
import type { CompactCatalogPosition } from "../../datasources/places/catalog-compact.datasource.js";
function scope(q: CatalogQuery) {
  const { cursor, offset, limit, ...filters } = q;
  // Keep tokens from before rating filters valid for the same default query.
  const { includeUnrated, ...rest } = filters;
  return createHash("sha256").update(JSON.stringify(includeUnrated ? rest : filters)).digest("hex").slice(0, 24);
}
type CatalogCursor = {
  id: string;
  value: string | number;
  rating?: { count: number; version: string };
};
export function decodeCatalogCursor(q: CatalogQuery): CatalogCursor | null {
  if (!q.cursor) return null;
  try {
    const parsed = JSON.parse(Buffer.from(q.cursor, "base64url").toString("utf8"));
    if (parsed.scope !== scope(q) || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(parsed.id) ||
      (q.sort === "distance" ? typeof parsed.value !== "number" || !Number.isFinite(parsed.value) :
        typeof parsed.value !== "string" || parsed.value.length > 400) ||
      q.sort === "updated" && !Number.isFinite(Date.parse(parsed.value))) throw new Error("Invalid cursor");
    if (q.sort === "top_rated" && (!/^[0-5](?:\.\d+)?$/.test(parsed.value) ||
      !Number.isInteger(parsed.rating?.count) || parsed.rating.count < 0 ||
      parsed.rating.count > 2147483647 || typeof parsed.rating.version !== "string" ||
      !/^\d+:\d+:\d+:-?\d{1,40}$/.test(parsed.rating.version))) throw new Error("Invalid rating cursor");
    return { id: parsed.id, value: parsed.value, ...(q.sort === "top_rated" && { rating: parsed.rating }) };
  } catch { throw new ValidationError("Invalid cursor or changed query filters"); }
}
export function encodeCatalogCursor(q: CatalogQuery, row: {
  id: string; name?: string; updated_at?: Date | string; distance_km?: number | null;
  cursor_updated_at?: string; cursor_rating_score?: string; ranking_count?: number; ranking_version?: string;
}): string {
  const rating = q.sort === "top_rated"
    ? { count: row.ranking_count, version: row.ranking_version }
    : undefined;
  const value = rating ? row.cursor_rating_score : q.sort === "id" ? row.id :
    q.sort === "distance" ? Number(row.distance_km) : q.sort === "name" ? row.name :
    row.cursor_updated_at ?? (row.updated_at ? new Date(row.updated_at).toISOString() : undefined);
  return Buffer.from(JSON.stringify({ scope: scope(q), id: row.id, value, rating })).toString("base64url");
}

export const catalogChangeKinds = ["", "brand", "category", "place", "vibe"] as const;
const position = { kind: z.enum(catalogChangeKinds), id: z.string().regex(/^[a-zA-Z0-9_-]{0,64}$/) };
const revision = z.string().regex(/^\d{1,19}$/).refine(value => BigInt(value) <= 9223372036854775807n);
const bootstrap = z.strictObject({ generation: z.uuid(), revision, ...position });
const delta = z.strictObject({ generation: z.uuid(), revision });
const changeCursor = z.union([bootstrap, delta]);
const legacy = z.strictObject({ revision: z.string().regex(/^\d{1,20}$/), ...position });
export type ChangeCursor = z.infer<typeof changeCursor>;

const compactPosition = z.strictObject({ generation: z.uuid(), revision, format: z.literal("compact"),
  kind: z.enum(["", "area", "brand", "category", "category_group", "country", "governorate", "vibe", "place"]),
  id: position.id,
}).refine(({ kind, id }) => ["area", "brand", "country", "governorate", "place"].includes(kind)
  ? z.uuid().safeParse(id).success : kind === "" ? id.length === 0 : id.length > 0);
export type CompactChangeCursor = z.infer<typeof delta> |
  (z.infer<typeof delta> & CompactCatalogPosition & { format: "compact" });
export type CatalogChangesCursor = ChangeCursor | CompactChangeCursor | "legacy" | null;

export function encodeChangeCursor(cursor: ChangeCursor | CompactChangeCursor) {
  return Buffer.from(JSON.stringify(cursor)).toString("base64url");
}

export function decodeChangeCursor(token: string | undefined): ChangeCursor | "legacy" | null {
  if (!token) return null;
  if (!/^[a-zA-Z0-9_-]+$/.test(token)) throw new Error("Invalid catalog cursor");
  const value: unknown = JSON.parse(Buffer.from(token, "base64url").toString("utf8"));
  const parsed = changeCursor.safeParse(value);
  if (parsed.success) return parsed.data;
  if (legacy.safeParse(value).success) return "legacy";
  throw new Error("Invalid catalog cursor");
}

export function decodeCompactChangeCursor(token: string | undefined): CompactChangeCursor | "legacy" | null {
  if (!token) return null;
  if (!/^[a-zA-Z0-9_-]+$/.test(token)) return "legacy";
  try {
    const value: unknown = JSON.parse(Buffer.from(token, "base64url").toString("utf8"));
    const parsed = z.union([compactPosition, delta]).safeParse(value);
    return parsed.success ? parsed.data : "legacy";
  } catch {
    return "legacy";
  }
}
