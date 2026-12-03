import type { Prisma } from "@prisma/client";
import { z } from "zod";
import type { CreateOutingDraftInput, OutingDraft } from "../../types/outings/outing.types.js";
import { ForbiddenError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { approvedVenueImages, outingVibe } from "../../services/outings/outing-v2.js";
import { entityImageUrl } from "../../services/media/entity-image.js";

type Tx = Prisma.TransactionClient;
const fixedDestinationOrder = -1;
const hourMs = 3_600_000;
const draftGuestIds = z.array(z.string().min(1).max(128)).max(50);
const draftPlace = z.object({
  id: z.string().optional(),
  name: z.string().trim().min(1).max(200),
  area: z.string().max(150).optional(),
  address: z.string().max(1000).optional(),
  category_id: z.string().max(64).optional(),
  latitude: z.number().min(-90).max(90).nullable().optional(),
  longitude: z.number().min(-180).max(180).nullable().optional(),
}).refine(place => (place.latitude == null) === (place.longitude == null), "Venue coordinates must be a pair");
const draftPlaces = z.array(draftPlace).max(5);

export const draftRelations = {
  outing_draft_guests_via_draft_id: { orderBy: { user_id: "asc" }, select: { user_id: true } },
  outing_draft_places_via_draft_id: {
    orderBy: [{ sort_order: "asc" }, { id: "asc" }],
    include: {
      places_ref: { select: {
        name_en: true, name_ar: true, areas_ref: { select: { name_en: true } },
        place_images_via_place_id: approvedVenueImages,
      } },
      place_categories_ref: { select: { category_group_id: true } },
    },
  },
} satisfies Prisma.outing_draftsInclude;

export function draftView(row: Prisma.outing_draftsGetPayload<{ include: typeof draftRelations }>): OutingDraft {
  const { outing_type, scheduled_at, ends_at, voting_enabled, vote_deadline,
    outing_draft_guests_via_draft_id: guests, outing_draft_places_via_draft_id: places, ...draft } = row;
  const destination = places.find(place => place.sort_order === fixedDestinationOrder);
  const selected = places.filter(place => place.sort_order >= 0);
  const first = destination ?? selected[0];
  const date = scheduled_at && new Date(scheduled_at.toISOString().slice(0,10) + "T00:00:00.000Z");
  return {
    ...draft, special_event: outing_type === "special_event",
    image_url: entityImageUrl(selected[0]?.places_ref?.place_images_via_place_id[0]?.media_assets_ref ?? null) ?? "",
    vibe: outingVibe(first?.category_id, first?.place_categories_ref?.category_group_id),
    scheduled_date: date, scheduled_hour: scheduled_at?.getUTCHours() ?? null, scheduled_minute: scheduled_at?.getUTCMinutes() ?? null,
    location_name: destination?.location_name ?? null, location_area: destination?.location_address ?? null,
    location_latitude: destination?.latitude ?? null, location_longitude: destination?.longitude ?? null,
    let_vote: voting_enabled,
    vote_deadline_hours: vote_deadline ? Math.min(168, Math.max(1,
      Math.round((vote_deadline.getTime() - row.created_at.getTime()) / hourMs))) : null,
    guest_ids: guests.map(guest => guest.user_id),
    selected_places: selected.map(place => ({
      id: place.place_id ?? "", name: place.location_name, area: place.places_ref?.areas_ref.name_en ?? "",
      address: place.location_address ?? "", category_id: place.category_id ?? "",
      name_en: place.places_ref?.name_en ?? "", name_ar: place.places_ref?.name_ar ?? "",
      latitude: place.latitude, longitude: place.longitude,
      imageUrl: entityImageUrl(place.places_ref?.place_images_via_place_id[0]?.media_assets_ref ?? null) ?? "",
      vibe: outingVibe(place.category_id, place.place_categories_ref?.category_group_id),
    })),
  };
}

export async function readDraft(tx: Tx, id: string) {
  const row = await tx.outing_drafts.findUnique({ where: { id }, include: draftRelations });
  return row ? draftView(row) : null;
}

function draftSchedule(data: CreateOutingDraftInput, current: OutingDraft | null) {
  const date = data.scheduled_date === undefined ? current?.scheduled_date : data.scheduled_date;
  if (!date) return null;
  const hour = data.scheduled_hour === undefined ? current?.scheduled_hour : data.scheduled_hour;
  const minute = data.scheduled_minute === undefined ? current?.scheduled_minute : data.scheduled_minute;
  // Existing clients transmit a UTC calendar date plus separate wall-clock parts.
  // Preserve that tuple in the draft. Publication supplies the actual instant.
  const scheduled = new Date(date);
  scheduled.setUTCHours(hour ?? 0, minute ?? 0, 0, 0);
  return scheduled;
}

export async function draftWrite(tx: Tx, data: CreateOutingDraftInput, current: OutingDraft | null) {
  const groupId = data.group_id === undefined ? current?.group_id : data.group_id;
  if (groupId && !await tx.group_members.findUnique({ where: {
    group_id_user_id: { group_id: groupId, user_id: data.user_id }, users_ref: { status: "active" },
  }, select: { user_id: true } })) throw new ForbiddenError("Current group membership required");
  const createdAt = current?.created_at ?? new Date();
  const occasion = data.occasion ?? current?.occasion ?? "none";
  const hours = data.vote_deadline_hours === undefined ? current?.vote_deadline_hours : data.vote_deadline_hours;
  const fields = {
    title: data.title, group_id: groupId, occasion, scheduled_at: draftSchedule(data,current),
    outing_type: (data.special_event ?? (data.occasion !== undefined ? occasion !== "none" : current?.special_event ?? (occasion !== "none"))) ? "special_event" : "group",
    voting_enabled: data.let_vote, vote_deadline: hours ? new Date(createdAt.getTime() + hours * hourMs) : null,
    updated_at: new Date(Math.max(Date.now(), (current?.updated_at?.getTime() ?? 0) + 1)),
  } satisfies Prisma.outing_draftsUncheckedUpdateInput;
  const draft = current
    ? await tx.outing_drafts.update({ where: { id: current.id }, data: fields })
    : await tx.outing_drafts.create({ data: { ...fields, id: data.id, user_id: data.user_id, created_at: createdAt } });
  if (data.guest_ids !== undefined) {
    const parsed = draftGuestIds.safeParse(data.guest_ids);
    if (!parsed.success) throw new ValidationError("Draft guest_ids must contain registered account IDs");
    const requested = [...new Set(parsed.data)];
    const guests = await tx.users.findMany({ where: { id: { in: requested }, status: "active" }, select: { id: true } });
    if (guests.length !== requested.length) throw new ValidationError("Draft guests must have active accounts");
    await tx.outing_draft_guests.deleteMany({ where: { draft_id: draft.id } });
    await tx.outing_draft_guests.createMany({ data: guests.map(guest => ({ draft_id: draft.id, user_id: guest.id })) });
  }
  if (data.selected_places !== undefined) {
    const parsed = draftPlaces.safeParse(data.selected_places);
    if (!parsed.success) throw new ValidationError("Draft selected_places must contain valid venues");
    await tx.outing_draft_places.deleteMany({ where: { draft_id: draft.id, sort_order: { gte: 0 } } });
    for (const [sort_order, place] of parsed.data.entries()) {
      const reference = z.uuid().safeParse(place.id);
      const venue = reference.success
        ? await tx.places.findUnique({ where: { id: reference.data }, select: { id: true, category_id: true } })
        : null;
      const category = place.category_id && !venue ? await tx.place_categories.findUnique({
        where: { id: place.category_id }, select: { id: true },
      }) : null;
      await tx.outing_draft_places.create({ data: {
        draft_id: draft.id, place_id: venue?.id, location_name: place.name,
        location_address: place.address || place.area, category_id: venue?.category_id ?? category?.id,
        latitude: place.latitude, longitude: place.longitude, sort_order,
      } });
    }
  }
  if ([data.location_name,data.location_area,data.location_latitude,data.location_longitude].some(value => value !== undefined)) {
    const name = data.location_name === undefined ? current?.location_name : data.location_name;
    const latitude = data.location_latitude === undefined ? current?.location_latitude : data.location_latitude;
    const longitude = data.location_longitude === undefined ? current?.location_longitude : data.location_longitude;
    if ((latitude == null) !== (longitude == null)) throw new ValidationError("Draft venue coordinates must be a pair");
    await tx.outing_draft_places.deleteMany({ where: { draft_id: draft.id, sort_order: fixedDestinationOrder } });
    if (name) await tx.outing_draft_places.create({ data: {
      draft_id: draft.id, location_name: name, latitude, longitude, sort_order: fixedDestinationOrder,
      location_address: data.location_area === undefined ? current?.location_area : data.location_area,
    } });
  }
  const result = await readDraft(tx, draft.id);
  if (!result) throw new NotFoundError("Draft");
  return result;
}
