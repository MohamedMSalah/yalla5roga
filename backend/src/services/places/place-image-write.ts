import type { Prisma, place_images_image_role } from "@prisma/client";
import { getMediaConfig } from "../../config/media.js";
import type { CreatePlaceImageInput, PlaceImage } from "../../types/places/place.types.js";
import { ForbiddenError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { buildMediaReference, parseMediaReference } from "../media/media.service.js";
import { closeToBranch, type PlaceImageWithdrawal, type VerifiedPlaceImage } from "./place-image-verification.js";

export const placeImageMedia = { media_assets_ref: { select: { id: true, external_url: true,
  media_provenance_via_media_asset_id: {
    where: { rights_status: "approved", availability_status: "available" },
    select: { provider: true, source_url: true, license: true, license_url: true, attribution: true },
    orderBy: [{ checked_at: { sort: "desc", nulls: "last" } }, { id: "asc" }], take: 1,
  },
} } } satisfies Prisma.place_imagesInclude;

export function placeImage(row: Prisma.place_imagesGetPayload<{ include: typeof placeImageMedia }>): PlaceImage {
  return {
    id: row.id, place_id: row.place_id,
    image_url: row.media_assets_ref.external_url ?? buildMediaReference(row.media_assets_ref.id),
    caption: row.caption_en ?? row.caption_ar, sort_order: row.sort_order,
    publication_status: row.publication_status, identity_status: row.identity_status,
    credit: row.media_assets_ref.media_provenance_via_media_asset_id[0] ?? null,
  };
}

export const publicImage = {
  publication_status: "published", identity_status: "verified",
  media_assets_ref: {
    status: "ready", visibility: "public",
    media_provenance_via_media_asset_id: { some: { rights_status: "approved", availability_status: "available" } },
  },
} satisfies Prisma.place_imagesWhereInput;

export async function writePlaceEnrichment(tx: Prisma.TransactionClient, placeId: string,
  images: readonly VerifiedPlaceImage[], withdrawals: readonly PlaceImageWithdrawal[] = []) {
  if (!images.length && !withdrawals.length) return 0;
  const [venue] = await tx.$queryRaw<Array<{ latitude: number; longitude: number }>>`
    SELECT latitude,longitude FROM places WHERE id=${placeId}::uuid AND publication_status='published'
    AND eligibility_status='eligible' FOR UPDATE`;
  if (!venue) return 0;

  let changes = 0;
  for (const withdrawal of withdrawals) {
    const result = await tx.media_provenance.updateMany({ where: {
      provider: "wikimedia-commons", provider_asset_id: { in: imageProviderIds(withdrawal) },
      rights_status: "approved", availability_status: "available",
      media_assets_ref: { place_images_via_media_asset_id: { some: { place_id: placeId, publication_status: "published" } } },
    }, data: {
      ...(withdrawal.reason === "original_removed" ? { availability_status: "unavailable" } : { rights_status: "rejected" }),
      checked_at: new Date(), rights_evidence: { recheck_reason: withdrawal.reason, provider: "wikimedia-commons" },
    } });
    changes += result.count;
  }
  if (!images.length) return changes;
  let hasCover = !!await tx.place_images.findFirst({ where: { place_id: placeId, publication_status: "published", image_role: "cover" }, select: { id: true } });
  for (const image of images) {
    if (!closeToBranch(venue, image.depictedPoint)) continue;
    const old = await tx.media_provenance.findFirst({
      where: { provider: image.provider, provider_asset_id: { in: imageProviderIds(image) } },
      include: { media_assets_ref: { include: { place_images_via_media_asset_id: true } } },
    });
    const asset = old?.media_assets_ref;
    const prior = asset?.place_images_via_media_asset_id.find(item => item.place_id === placeId);
    if ((asset && (asset.owner_user_id || asset.storage_type !== "external" || asset.status !== "ready" ||
        asset.place_images_via_media_asset_id.some(item => item.place_id !== placeId))) || old?.rights_status === "rejected" ||
        prior?.publication_status === "archived" || prior?.identity_status === "rejected") continue;

    // Keep any curated attachment and its existing cover position. Reuse the V2 legacy asset when it is the same original.
    const duplicate = await tx.media_assets.findFirst({ where: { purpose: "place_image",
      ...(asset && { id: { not: asset.id } }), OR: [{ content_hash: image.sha256 }, { external_url: image.imageUrl }],
      place_images_via_media_asset_id: { some: { identity_status: "verified" } },
    }, select: { id: true } });
    if (duplicate) continue;

    const data = { external_url: image.imageUrl, content_hash: image.sha256, mime_type: image.mime,
      width: image.width, height: image.height, file_size: BigInt(image.size), visibility: "public" as const, verified_at: image.checkedAt };
    const media = asset ? await tx.media_assets.update({ where: { id: asset.id }, data })
      : await tx.media_assets.create({ data: { ...data, storage_type: "external", status: "ready", purpose: "place_image" } });
    const rights = { provider_asset_id: image.externalId, source_url: image.sourceUrl, license: image.license,
      license_url: image.licenseUrl, attribution: image.attribution, rights_status: "approved" as const,
      availability_status: "available" as const, checked_at: image.checkedAt,
      rights_evidence: { author: image.author, sha1: image.sha1, commercial_use_allowed: true, method: "commons_original_and_sha1" } };
    if (old) await tx.media_provenance.update({ where: { id: old.id }, data: rights });
    else await tx.media_provenance.create({ data: { ...rights, media_asset_id: media.id, provider: image.provider } });

    if (prior?.publication_status === "published" && prior.identity_status === "verified") {
      if (old?.attribution !== image.attribution || old.license_url !== image.licenseUrl || asset?.external_url !== image.imageUrl) changes++;
      continue;
    }
    const role = hasCover ? "gallery" : "cover";
    const fields = { image_role: role, publication_status: "published", identity_status: "verified",
      caption_en: image.title.slice(5), identity_evidence: { method: image.identityMethod,
        identity: image.identityReference, coordinates: image.depictedPoint },
    } satisfies Prisma.place_imagesUncheckedUpdateInput;
    await tx.place_images.upsert({ where: { place_id_media_asset_id: { place_id: placeId, media_asset_id: media.id } },
      create: { ...fields, place_id: placeId, media_asset_id: media.id }, update: fields });
    hasCover = true;
    changes++;
  }
  return changes;
}

function imageProviderIds(image: Pick<VerifiedPlaceImage, "externalId" | "title">) {
  return [image.externalId, image.title.slice(5).replaceAll(" ", "_")];
}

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
