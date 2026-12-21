import { z } from "zod";
import { mediaImageUrlSchema } from "../media/image-url.validator.js";
import { catalogRatingFilters } from "./catalog.validator.js";

const vibeSchema = z.enum(["food", "activity", "outdoor", "movie"]);
const priceLevelSchema = z.enum([
  "free",
  "budget",
  "moderate",
  "expensive",
  "luxury",
]);
const weekdaySchema = z.enum([
  "monday",
  "tuesday",
  "wednesday",
  "thursday",
  "friday",
  "saturday",
  "sunday",
]);
const imageRightsSchema = z.strictObject({
  license: z.string().trim().min(1).max(128),
  source_url: z.url({ protocol: /^https?$/ }).max(2048),
  attribution: z.string().trim().min(1).max(1000),
});

export const createPlaceBodySchema = z.object({
  brand_id: z.guid().nullable().optional(),
  branch_name: z.string().trim().min(1).max(100).nullable().optional(),
  brand: z.object({ name: z.string().trim().min(2).max(100), aliases: z.array(z.string().trim().min(2).max(100)).max(20).default([]),
    identity: z.string().regex(/^wikidata:Q[1-9][0-9]*$/).optional() }).optional(),
  source: z.literal("manual").optional(),
  source_type: z.literal("place").optional(),
  source_id: z.string().trim().min(1).max(128).optional(),
  area_id: z.guid().optional(),
  category_id: z
    .string()
    .regex(/^[a-z0-9_]+$/)
    .max(64)
    .optional(),
  vibes: z
    .array(
      z
        .string()
        .regex(/^[a-z0-9_]+$/)
        .max(64),
    )
    .max(50)
    .optional(),
  name_ar: z.string().trim().max(100).optional(),
  name_en: z.string().trim().max(100).optional(),
  address: z.string().trim().max(1000).optional(),
  city: z.string().trim().max(100).optional(),
  district: z.string().trim().max(100).optional(),
  phone: z.string().trim().max(100).optional(),
  website: z.url().max(2048).optional(),
  opening_hours: z.string().trim().max(1000).optional(),
  status: z
    .enum(["active", "temporarily_closed", "permanently_closed", "unverified"])
    .optional(),
  name: z.string().trim().min(1).max(100),
  area: z.string().trim().max(100).optional(),
  vibe: vibeSchema.optional(),
  description: z.string().trim().max(1000).optional(),
  cover_image_url: z.union([mediaImageUrlSchema, z.literal("")]).optional(),
  cover_image_rights: imageRightsSchema.optional(),
  price_level: priceLevelSchema.optional(),
  price_min: z.number().nonnegative().optional().nullable(),
  price_max: z.number().nonnegative().optional().nullable(),
  currency: z.string().trim().toUpperCase().regex(/^[A-Z]{3}$/).optional(),
  latitude: z.number().min(-90).max(90).optional().nullable(),
  longitude: z.number().min(-180).max(180).optional().nullable(),
  featured: z.boolean().optional(),
});

export const updatePlaceBodySchema = createPlaceBodySchema.omit({ brand: true, source: true, source_type: true, source_id: true }).partial();

// Stable imported PostgreSQL UUIDs can have arbitrary version and variant bits.
export const placeIdParamsSchema = z.object({
  id: z.guid(),
});

export const listPlacesQuerySchema = z.object({
  featured: z
    .enum(["true", "false"])
    .optional()
    .transform((value) => value === "true"),
});

/** radiusKm is clamped to 0.5..50 and limit to at most 50 by the datasource. */
const coordinate = (min: number, max: number) =>
  z.preprocess(
    (value) => typeof value === "string" && value.trim() !== "" ? Number(value) : value,
    z.number().min(min).max(max),
  );

export const nearbyPlacesQuerySchema = z.object({
  ...catalogRatingFilters,
  sort: z.enum(["distance", "top_rated"]).optional(),
  lat: coordinate(-90, 90),
  lng: coordinate(-180, 180),
  radiusKm: z.coerce.number().positive().optional(),
  vibe: vibeSchema.optional(),
  limit: z.coerce.number().int().positive().optional(),
  offset: z.coerce.number().int().nonnegative().optional(),
});

/**
 * place_hours.opens_at / closes_at are Postgres TIME columns.
 * Accept "HH:mm", "HH:mm:ss", or a full ISO datetime (time portion used).
 */
const timeOfDaySchema = z
  .union([z.string(), z.date()])
  .nullable()
  .optional()
  .transform((value, ctx) => {
    if (value == null || value === "") return null;
    if (value instanceof Date) {
      if (Number.isNaN(value.getTime())) {
        ctx.addIssue({ code: "custom", message: "Invalid time" });
        return z.NEVER;
      }
      return value;
    }

    const trimmed = value.trim();
    const hm = /^([01]?\d|2[0-3]):([0-5]\d)(?::([0-5]\d))?$/.exec(trimmed);
    if (hm) {
      const hours = Number(hm[1]);
      const minutes = Number(hm[2]);
      const seconds = Number(hm[3] ?? "0");
      return new Date(Date.UTC(1970, 0, 1, hours, minutes, seconds));
    }

    const parsed = new Date(trimmed);
    if (Number.isNaN(parsed.getTime())) {
      ctx.addIssue({
        code: "custom",
        message: "Expected HH:mm, HH:mm:ss, or an ISO datetime",
      });
      return z.NEVER;
    }
    return parsed;
  });

export const upsertPlaceHourBodySchema = z
  .object({
    day: weekdaySchema,
    opens_at: timeOfDaySchema,
    closes_at: timeOfDaySchema,
    is_closed: z.boolean().optional(),
    closes_next_day: z.boolean().optional(),
  })
  .superRefine((data, ctx) => {
    const closed = data.is_closed === true;
    if (!closed && (data.opens_at == null || data.closes_at == null)) {
      ctx.addIssue({
        code: "custom",
        path: ["opens_at"],
        message:
          "opens_at and closes_at are required when is_closed is false or omitted",
      });
    }
  });

export const placeHourIdParamsSchema = z.object({
  id: z.guid(),
  hourId: z.uuid(),
});

export const createPlaceImageBodySchema = z.object({
  image_url: mediaImageUrlSchema,
  caption: z.string().trim().max(200).optional().nullable(),
  sort_order: z.number().int().optional(),
  rights: imageRightsSchema.optional(),
});

export const placeImageIdParamsSchema = z.object({
  id: z.guid(),
  imageId: z.uuid(),
});

export const createPlacePriceBodySchema = z.object({
  label: z.string().trim().min(1).max(80),
  amount: z.number().nonnegative(),
  currency: z.string().trim().toUpperCase().regex(/^[A-Z]{3}$/).optional(),
  pricing_unit: z.enum(["per_person", "per_item", "per_group", "admission", "other"]).optional(),
});

export const placePriceIdParamsSchema = z.object({
  id: z.guid(),
  priceId: z.uuid(),
});
