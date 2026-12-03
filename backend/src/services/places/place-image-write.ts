import type { Prisma, place_images_image_role } from "@prisma/client";
import { getMediaConfig } from "../../config/media.js";
import type { CreatePlaceImageInput, PlaceImage } from "../../types/places/place.types.js";
import { ForbiddenError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { buildMediaReference, parseMediaReference } from "../media/media.service.js";

export const placeImageMedia = { media_assets_ref: { select: { id: true, external_url: true } } } satisfies Prisma.place_imagesInclude;

export function placeImage(row: Prisma.place_imagesGetPayload<{ include: typeof placeImageMedia }>): PlaceImage {
  return {
    id: row.id, place_id: row.place_id,
    image_url: row.media_assets_ref.external_url ?? buildMediaReference(row.media_assets_ref.id),
    caption: row.caption_en ?? row.caption_ar, sort_order: row.sort_order,
    publication_status: row.publication_status, identity_status: row.identity_status,
  };
}

export const publicImage = {
  publication_status: "published", identity_status: "verified",
  media_assets_ref: {
    status: "ready", visibility: "public",
    media_provenance_via_media_asset_id: { some: { rights_status: "approved", availability_status: "available" } },
  },
} satisfies Prisma.place_imagesWhereInput;

export async function attachPlaceImage(
  tx: Prisma.TransactionClient, input: CreatePlaceImageInput, curatorId?: string,
  role: place_images_image_role = "gallery",
): Promise<PlaceImage> {
  const { place_id, image_url, caption, sort_order, rights } = input;
  const assetId = parseMediaReference(image_url);
  if (rights && !curatorId) throw new ForbiddenError("A curator must verify publication rights");
  const asset = assetId
    ? await tx.media_assets.findUnique({ where: { id: assetId, purpose: "place_image", status: "ready" } })
    : await externalImage(tx, image_url, curatorId);
  if (!asset) throw new NotFoundError("Confirmed place image");
  if (assetId && asset.owner_user_id !== curatorId) throw new ForbiddenError("Image belongs to another account");

  if (rights) {
    // A curator attests provenance separately from byte confirmation.
    const source = safeImageUrl(rights.source_url);
    const provenance = { source_url: source, license: rights.license, attribution: rights.attribution,
      rights_status: "approved", availability_status: "available", checked_at: new Date(),
      rights_evidence: { curator_id: curatorId, recorded_from: "curator" } } satisfies Prisma.media_provenanceUncheckedUpdateInput;
    const key = asset.id;
    await tx.media_provenance.upsert({
      where: { provider_provider_asset_id: { provider: "curator", provider_asset_id: key } },
      create: { ...provenance, media_asset_id: asset.id, provider: "curator", provider_asset_id: key },
      update: provenance,
    });
    await tx.media_assets.update({ where: { id: asset.id }, data: { visibility: "public" } });
  }

  const old = await tx.place_images.findUnique({
    where: { place_id_media_asset_id: { place_id, media_asset_id: asset.id } },
    select: { id: true, publication_status: true, identity_status: true, image_role: true },
  });
  const image_role = old?.image_role === "cover" ? "cover" : role;
  const publication_status = rights ? "published" : old?.publication_status ?? "draft";
  const identity_status = rights ? "verified" : old?.identity_status ?? "pending";
  if (image_role === "cover" && publication_status === "published") {
    await tx.place_images.updateMany({
      where: { place_id, image_role: "cover", publication_status: "published", media_asset_id: { not: asset.id } },
      data: { image_role: "gallery" },
    });
  }

  const fields = { image_role, publication_status, identity_status, caption_en: caption, sort_order,
    identity_evidence: rights ? { curator_id: curatorId, recorded_from: "curator" } : undefined,
  };
  return placeImage(await tx.place_images.upsert({
    where: { place_id_media_asset_id: { place_id, media_asset_id: asset.id } },
    create: { ...fields, place_id, media_asset_id: asset.id }, update: fields, include: placeImageMedia,
  }));
}

async function externalImage(tx: Prisma.TransactionClient, input: string, curatorId?: string) {
  const external_url = safeImageUrl(input);
  const owner_user_id = curatorId ?? null;
  const existing = await tx.media_assets.findFirst({
    where: { storage_type: "external", external_url, purpose: "place_image", status: "ready", owner_user_id },
    orderBy: { id: "asc" },
  });
  return existing ?? tx.media_assets.create({ data: {
    storage_type: "external", external_url, purpose: "place_image", status: "ready", owner_user_id, visibility: "private",
  } });
}

function safeImageUrl(raw: string): string {
  const url = URL.parse(raw);
  if (!url || !["http:", "https:"].includes(url.protocol) || url.username || url.password ||
    url.searchParams.has("X-Amz-Signature") || url.hostname === URL.parse(getMediaConfig().r2.endpoint ?? "")?.hostname) {
    throw new ValidationError("Provide a stable image URL or a confirmed media reference");
  }
  return url.toString();
}
