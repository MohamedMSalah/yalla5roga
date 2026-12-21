import { createHash } from "node:crypto";
import { Prisma, type operational_status, type places } from "@prisma/client";
import { z } from "zod";
import { prisma } from "../../config/database.js";
import { AppError, ConflictError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { assertActiveCategory, assertBrandMarket, locatePlaceArea, prepareBranch, setPlaceBranch } from "../../services/places/branch-write.js";
import { notifyCatalogChanged } from "../../services/places/catalog-notifications.js";
import { normalizedName } from "../../services/places/import-normalization.js";
import { parseHours } from "../../services/places/import-ancillary.js";
import { attachPlaceImage, placeImage, placeImageMedia, publicImage } from "../../services/places/place-image-write.js";
import { catalogQuerySchema } from "../../validators/places/catalog.validator.js";
import type {
  CreatePlaceImageInput, CreatePlaceInput, CreatePlacePriceInput, FindNearbyPlacesInput,
  NearbyPlace, Place, PlaceHour, PlaceImage, PlacePrice, UpdatePlaceInput, UpsertPlaceHourInput, Weekday,
} from "../../types/places/place.types.js";
import { CatalogDatasource } from "./catalog.datasource.js";

const ruleCategories = z.object({ allowed_categories: z.array(z.string()) });
const detailQuery = catalogQuerySchema.parse({});
const hoursInclude = {
  place_opening_intervals_via_place_id_weekday: { orderBy: [{ opens_at: "asc" }, { id: "asc" }] },
} satisfies Prisma.place_opening_daysInclude;

function closedDayId(placeId: string, day: Weekday) {
  const hash = createHash("sha256").update(`${placeId}:${day}`).digest("hex");
  return `${hash.slice(0,8)}-${hash.slice(8,12)}-5${hash.slice(13,16)}-8${hash.slice(17,20)}-${hash.slice(20,32)}`;
}

function serializeHours(row: Prisma.place_opening_daysGetPayload<{ include: typeof hoursInclude }>): PlaceHour[] {
  const base = { place_id: row.place_id, day: row.weekday };
  if (row.day_status === "closed") {
    return [{ ...base, id: closedDayId(row.place_id,row.weekday), is_closed: true,
      opens_at: null, closes_at: null, closes_next_day: false }];
  }
  return row.place_opening_intervals_via_place_id_weekday.map(interval => ({
    ...base, id: interval.id, is_closed: false, opens_at: interval.opens_at, closes_at: interval.closes_at,
    closes_next_day: interval.closes_next_day,
  }));
}

async function syncManualHours(tx: Prisma.TransactionClient, data: UpsertPlaceHourInput) {
  const { place_id, day } = data;
  const isClosed = data.is_closed === true;
  const opens = data.opens_at ?? null;
  const closes = data.closes_at ?? null;
  if (!isClosed && (!opens || !closes)) throw new ValidationError("Opening and closing time are required");
  const closesNextDay = !isClosed && (data.closes_next_day ??
    (opens !== null && closes !== null && timeOfDay(closes) <= timeOfDay(opens)));
  if (!isClosed && opens && closes) {
    const openAt = timeOfDay(opens), closeAt = timeOfDay(closes);
    if (closesNextDay ? closeAt > openAt : closeAt <= openAt) throw new ValidationError("Invalid opening interval");
  }
  const verified_at = new Date();
  // Keep an existing interval ID for retries of the single-interval manual form.
  const existing = await tx.place_opening_intervals.findFirst({
    where: { place_id, weekday: day }, orderBy: [{ opens_at: "asc" }, { id: "asc" }], select: { id: true },
  });
  await tx.place_opening_intervals.deleteMany({
    where: { place_id, weekday: day, ...(!isClosed && existing && { id: { not: existing.id } }) },
  });
  await tx.place_opening_days.upsert({
    where: { place_id_weekday: { place_id, weekday: day } },
    create: { place_id, weekday: day, day_status: isClosed ? "closed" : "open", source: "manual", verified_at },
    update: { day_status: isClosed ? "closed" : "open", source: "manual", verified_at },
  });
  if (!isClosed && opens && closes) {
    const fields = { opens_at: opens, closes_at: closes, closes_next_day: closesNextDay };
    if (existing) await tx.place_opening_intervals.update({ where: { id: existing.id }, data: fields });
    else await tx.place_opening_intervals.create({ data: { ...fields, place_id, weekday: day } });
  }
  const row = await tx.place_opening_days.findUniqueOrThrow({
    where: { place_id_weekday: { place_id, weekday: day } }, include: hoursInclude,
  });
  const result = serializeHours(row)[0];
  if (!result) throw new ConflictError("Opening interval could not be saved");
  return result;
}

function timeOfDay(value: Date) {
  return ((value.getUTCHours() * 60 + value.getUTCMinutes()) * 60 + value.getUTCSeconds()) * 1000 + value.getUTCMilliseconds();
}

async function getPolicy(tx: Prisma.TransactionClient, countryId: string, categoryId: string) {
  const policy = await tx.place_eligibility_policies.findFirst({
    where: { country_id: countryId, is_active: true }, orderBy: { version: "desc" }, select: { version: true, rules: true },
  });
  const categories = ruleCategories.safeParse(policy?.rules);
  if (!policy || !categories.success || !categories.data.allowed_categories.includes(categoryId)) {
    throw new ValidationError("This category is unavailable under the active country catalog policy");
  }
  return policy.version;
}

function mapStatus(status: NonNullable<CreatePlaceInput["status"]>,
  existing?: places): Pick<places,"operational_status"|"publication_status"|"eligibility_status"> {
  if (status === "unverified") return { operational_status: "unknown", publication_status: "review", eligibility_status: "review_pending" };
  const operational_status: operational_status = status === "active" ? "open" : status;
  return {
    operational_status,
    publication_status: status === "permanently_closed" ? "archived" : "published",
    eligibility_status: existing?.eligibility_status === "excluded" ? "excluded" : "eligible",
  };
}

function ownFields(input: UpdatePlaceInput) {
  const { name, name_en, name_ar, branch_name, description, address, phone, website, featured } = input;
  return { name, name_en, name_ar, branch_name, description, address, phone, website, featured,
    normalized_name: name === undefined ? undefined : normalizedName(name),
    normalized_address: address === undefined ? undefined : normalizedName(address),
  };
}

async function lockPlace(tx: Prisma.TransactionClient, id: string) {
  const [row] = await tx.$queryRaw<{ id: string }[]>`SELECT id FROM places WHERE id=${id}::uuid FOR UPDATE`;
  if (!row) throw new NotFoundError("Place");
}

async function assertDiscoverable(tx: Prisma.TransactionClient, id: string) {
  const [row] = await tx.$queryRaw<{id: string}[]>`SELECT id FROM discoverable_places WHERE id=${id}::uuid`;
  if (!row) throw new NotFoundError("Place");
}

async function recordManualSource(tx: Prisma.TransactionClient, placeId: string, externalId: string) {
  const source = await tx.data_sources.findUnique({
    where: { id: "manual", is_active: true },
    select: { id: true, default_license: true, attribution: true },
  });
  if (!source?.default_license || !source.attribution) {
    throw new AppError(503, "Manual catalog source is unavailable");
  }
  await tx.place_sources.createMany({ data: {
    source_id: source.id, object_type: "place", external_id: externalId, place_id: placeId,
    license: source.default_license, attribution: source.attribution, source_status: "active", source_payload: { curated: true },
  }, skipDuplicates: true });
}

async function writeAncillary(tx: Prisma.TransactionClient, id: string, input: UpdatePlaceInput, defaultCurrency: string, curatorId?: string) {
  if (input.vibes !== undefined) {
    const ids = [...new Set(input.vibes)];
    if (await tx.vibes.count({ where: { id: { in: ids }, is_active: true } }) !== ids.length)
      throw new ValidationError("Every vibe must be active");
    await tx.place_vibes.deleteMany({ where: { place_id: id, source: "manual" } });
    for (const vibeId of ids) {
      const data = { place_id: id, vibe_id: vibeId, source: "manual", evidence: { curated: true } };
      await tx.place_vibes.upsert({ where: { place_id_vibe_id: { place_id: id, vibe_id: vibeId } }, create: data, update: data });
    }
  }
  if (input.price_level !== undefined || input.price_min !== undefined || input.price_max !== undefined || input.currency !== undefined) {
    const previous = await tx.place_budgets.findUnique({ where: { place_id: id } });
    const budget_level = input.price_level ?? previous?.budget_level;
    if (!budget_level) throw new ValidationError("price_level is required for a budget");
    const min_per_person = input.price_min === undefined ? previous?.min_per_person ?? null : input.price_min;
    const max_per_person = input.price_max === undefined ? previous?.max_per_person ?? null : input.price_max;
    if (min_per_person !== null && max_per_person !== null && Number(min_per_person) > Number(max_per_person))
      throw new ValidationError("price_min cannot exceed price_max");
    const data = { budget_level, min_per_person, max_per_person,
      currency: (input.currency ?? previous?.currency ?? defaultCurrency).toUpperCase(),
      source: "manual", verified_at: new Date() };
    await tx.place_budgets.upsert({ where: { place_id: id }, create: { ...data, place_id: id }, update: data });
  }
  if (input.opening_hours) {
    const parsed = parseHours(input.opening_hours, true);
    if (!parsed.supported) throw new ValidationError("Use the hours endpoint for this schedule");
    await tx.place_opening_days.deleteMany({ where: { place_id: id, source: "manual" } });
    for (const hours of parsed.rows) await syncManualHours(tx, { ...hours, place_id: id });
  }
  if (input.cover_image_url !== undefined) {
    if (input.cover_image_url) await attachPlaceImage(tx, {
      place_id: id, image_url: input.cover_image_url, rights: input.cover_image_rights,
    }, curatorId, "cover");
    else await tx.place_images.updateMany({ where: { place_id: id, image_role: "cover" }, data: { image_role: "gallery" } });
  }
}

async function curateProjection(tx: Prisma.TransactionClient, row: places): Promise<Place> {
  const visible = await new CatalogDatasource(tx).byId(row.id);
  if (visible) {
    const { rating_row: _rating, ...result } = visible;
    return result;
  }
  const [area, branch] = await Promise.all([
    tx.areas.findUniqueOrThrow({ where: { id: row.area_id }, select: {
      name_en: true, governorates_ref: { select: { id: true, name_en: true, country_id: true } },
    } }),
    tx.branch.findUnique({ where: { place_id: row.id }, select: { brand_id: true } }),
  ]);
  return {
    id: row.id, branch_id: row.id, brand_id: branch?.brand_id ?? null, branch_name: row.branch_name,
    name: row.name, name_ar: row.name_ar, name_en: row.name_en, address: row.address, description: row.description ?? "",
    area: area.name_en, city: area.governorates_ref.name_en, district: area.name_en,
    area_id: row.area_id, governorate_id: area.governorates_ref.id, country_id: area.governorates_ref.country_id,
    category_id: row.category_id, latitude: row.latitude, longitude: row.longitude, phone: row.phone, website: row.website,
    created_at: row.created_at, updated_at: row.updated_at, cover_image_url: "",
    status: row.operational_status === "permanently_closed" ? "permanently_closed" : "unverified",
    is_active: false, featured: row.featured, source: "manual", vibes: [],
  };
}

function price(row: Prisma.place_pricesGetPayload<{}>): PlacePrice {
  const { id, place_id, label, currency, amount, pricing_unit } = row;
  return { id, place_id, label, currency, amount: amount.toString(), pricing_unit };
}

export class PlaceDatasource {
  async findById(id: string): Promise<Place | null> {
    const row = await prisma.places.findUnique({ where: { id }, select: { id: true, name: true } });
    return row;
  }

  async findMany(): Promise<Place[]> {
    return (await new CatalogDatasource().list(detailQuery)).places;
  }

  async findFeatured(): Promise<Place[]> {
    return (await new CatalogDatasource().list({ ...detailQuery, featured: "true" })).places;
  }

  async findNearby(opts: FindNearbyPlacesInput): Promise<NearbyPlace[]> {
    const q = catalogQuerySchema.parse({ ...opts, sort: "distance",
      radiusKm: Math.min(50, Math.max(0.5, opts.radiusKm ?? 5)), limit: Math.min(50, opts.limit ?? 20) });
    return (await new CatalogDatasource().list(q)).places.flatMap(row =>
      row.distance_km !== null ? [{ ...row, distance_km: row.distance_km }] : []);
  }

  create(input: CreatePlaceInput, curatorId?: string): Promise<Place> {
    return prisma.$transaction(async tx => {
      const branch = await prepareBranch(tx, input);
      if ("existingId" in branch && branch.existingId) {
        const existing = await tx.places.findUniqueOrThrow({ where: { id: branch.existingId } });
        if (input.source_id) await recordManualSource(tx, existing.id, input.source_id);
        return curateProjection(tx, existing);
      }
      if (!branch.fields) throw new ValidationError("Place classification is required");
      const policyVersion = await getPolicy(tx, branch.area.country_id, branch.fields.category_id);
      const country = await tx.countries.findUniqueOrThrow({ where: { id: branch.area.country_id }, select: { default_currency: true } });
      const row = await tx.places.create({ data: {
        ...ownFields(input), ...branch.fields, ...mapStatus(input.status ?? "active"),
        name: input.name, normalized_name: normalizedName(input.name), manually_managed: true,
        eligibility_policy_version: policyVersion, geography_verified_at: new Date(),
      } });
      if (branch.brandId) await setPlaceBranch(tx, row.id, branch.brandId);
      if (input.source_id) await recordManualSource(tx, row.id, input.source_id);
      await writeAncillary(tx, row.id, input, country.default_currency, curatorId);
      await notifyCatalogChanged(tx);
      return curateProjection(tx, row);
    });
  }

  update(id: string, input: UpdatePlaceInput, curatorId?: string): Promise<Place> {
    return prisma.$transaction(async tx => {
      await lockPlace(tx, id);
      const old = await tx.places.findUniqueOrThrow({ where: { id }, include: {
        branch: { select: { brand_id: true } },
        areas_ref: { select: { governorates_ref: { select: { country_id: true } } } },
      } });
      const latitude = input.latitude === undefined ? old.latitude : input.latitude;
      const longitude = input.longitude === undefined ? old.longitude : input.longitude;
      if (latitude == null || longitude == null) throw new ValidationError("A physical branch requires coordinates");
      const locationChanged = input.latitude !== undefined || input.longitude !== undefined || input.area_id !== undefined ||
        input.area !== undefined || input.district !== undefined;
      const area = await locatePlaceArea(tx, {
        latitude, longitude, areaId: input.area_id ?? (locationChanged ? undefined : old.area_id),
        areaName: input.area ?? input.district,
      });
      if (!area) throw new ValidationError("Select a verified area that covers the branch coordinates");
      const category_id = await assertActiveCategory(tx, input.category_id ?? old.category_id);
      const oldBrandId = old.branch?.brand_id ?? null;
      const brandId = input.brand_id === undefined ? oldBrandId : input.brand_id;
      if (brandId) await assertBrandMarket(tx, brandId, area.country_id);
      const statuses = input.status ? mapStatus(input.status, old) : undefined;
      if (statuses?.publication_status === "published" && statuses.eligibility_status !== "eligible")
        throw new ConflictError("Excluded venues require a policy review before publication");
      const country = await tx.countries.findUniqueOrThrow({ where: { id: area.country_id }, select: { default_currency: true } });
      const eligibility_policy_version = await getPolicy(tx, area.country_id, category_id);
      // The old projection must clear before a simultaneous country/brand move.
      const detached = oldBrandId !== null && oldBrandId !== brandId &&
        old.areas_ref.governorates_ref.country_id !== area.country_id;
      if (detached) await setPlaceBranch(tx, id, null);
      const row = await tx.places.update({ where: { id }, data: {
        ...ownFields(input), ...statuses, area_id: area.id, category_id, latitude, longitude,
        timezone: area.timezone, eligibility_policy_version, manually_managed: true,
      } });
      if (brandId !== (detached ? null : oldBrandId)) await setPlaceBranch(tx, id, brandId);
      if (old.operational_status !== row.operational_status) await tx.place_status_history.create({ data: {
        place_id: id, old_status: old.operational_status, new_status: row.operational_status,
        reason: "curator", evidence: { curated: true },
      } });
      await writeAncillary(tx, id, input, country.default_currency, curatorId);
      await notifyCatalogChanged(tx);
      return curateProjection(tx,row);
    });
  }

  delete(id: string): Promise<Place> {
    return this.update(id, { status: "permanently_closed" });
  }

  async listHours(placeId: string): Promise<PlaceHour[]> {
    return prisma.$transaction(async tx => {
      await assertDiscoverable(tx,placeId);
      const days = await tx.place_opening_days.findMany({
        where: { place_id: placeId }, include: hoursInclude, orderBy: { weekday: "asc" },
      });
      return days.flatMap(serializeHours);
    }, { isolationLevel: "RepeatableRead" });
  }

  upsertHour(input: UpsertPlaceHourInput): Promise<PlaceHour> {
    return prisma.$transaction(async tx => {
      await lockPlace(tx,input.place_id);
      const result = await syncManualHours(tx,input);
      await notifyCatalogChanged(tx);
      return result;
    });
  }

  deleteHour(placeId: string, id: string): Promise<PlaceHour> {
    return prisma.$transaction(async tx => {
      await lockPlace(tx,placeId);
      const days = await tx.place_opening_days.findMany({ where: { place_id: placeId }, include: hoursInclude });
      const match = days.flatMap(serializeHours).find(row => row.id === id);
      if (!match) throw new NotFoundError("Place hour");
      if (!match.is_closed) await tx.place_opening_intervals.delete({ where: { id, place_id: placeId } });
      if (match.is_closed || !await tx.place_opening_intervals.count({ where: { place_id: placeId, weekday: match.day } })) {
        await tx.place_opening_days.delete({ where: { place_id_weekday: { place_id: placeId, weekday: match.day } } });
      }
      await notifyCatalogChanged(tx);
      return match;
    });
  }

  async listImages(placeId: string): Promise<PlaceImage[]> {
    return prisma.$transaction(async tx => {
      await assertDiscoverable(tx,placeId);
      const rows = await tx.place_images.findMany({
        where: { place_id: placeId, ...publicImage },
        orderBy: [{ image_role: "asc" }, { sort_order: "asc" }, { id: "asc" }], include: placeImageMedia,
      });
      return rows.map(placeImage);
    }, { isolationLevel: "RepeatableRead" });
  }

  createImage(input: CreatePlaceImageInput, curatorId?: string): Promise<PlaceImage> {
    return prisma.$transaction(async tx => {
      await lockPlace(tx,input.place_id);
      const result = await attachPlaceImage(tx,input,curatorId);
      await notifyCatalogChanged(tx);
      return result;
    });
  }

  deleteImage(placeId: string, id: string): Promise<PlaceImage> {
    return prisma.$transaction(async tx => {
      await lockPlace(tx,placeId);
      const row = await tx.place_images.update({
        where: { id, place_id: placeId, publication_status: { not: "archived" } },
        data: { publication_status: "archived" }, include: placeImageMedia,
      });
      await notifyCatalogChanged(tx);
      return placeImage(row);
    });
  }

  async listPrices(placeId: string): Promise<PlacePrice[]> {
    return prisma.$transaction(async tx => {
      await assertDiscoverable(tx,placeId);
      const rows = await tx.place_prices.findMany({ where: { place_id: placeId }, orderBy: [{ label: "asc" },{ id: "asc" }] });
      return rows.map(price);
    }, { isolationLevel: "RepeatableRead" });
  }

  createPrice(input: CreatePlacePriceInput): Promise<PlacePrice> {
    return prisma.$transaction(async tx => {
      await lockPlace(tx, input.place_id);
      const row = await tx.places.findUniqueOrThrow({ where: { id: input.place_id }, select: {
        areas_ref: { select: { governorates_ref: { select: { countries_ref: { select: { default_currency: true } } } } } },
      } });
      const result = await tx.place_prices.create({ data: { ...input, source: "manual",
        currency: input.currency ?? row.areas_ref.governorates_ref.countries_ref.default_currency,
        pricing_unit: input.pricing_unit ?? "other", verified_at: new Date(),
      } });
      await notifyCatalogChanged(tx);
      return price(result);
    });
  }

  deletePrice(placeId: string, id: string): Promise<PlacePrice> {
    return prisma.$transaction(async tx => {
      await lockPlace(tx,placeId);
      const result = await tx.place_prices.delete({ where: { id, place_id: placeId } });
      await notifyCatalogChanged(tx);
      return price(result);
    });
  }
}
