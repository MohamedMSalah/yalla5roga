import { prisma } from "../../config/database.js";
import type { Prisma } from "@prisma/client";
import { ConflictError, NotFoundError } from "../../utils/errors.js";
import type { VerifiedMediaObject } from "../../repositories/media/i-media.repository.js";
import type {
  CreateUploadInput,
  MediaAsset,
  MediaPurpose,
  MediaStatus,
} from "../../types/media/media.types.js";

const relations = {
  users_via_profile_media_id: { select: { id: true }, take: 1 },
  groups_via_profile_media_id: { select: { id: true }, take: 1 },
  outings_via_cover_media_id: { select: { id: true }, take: 1 },
  chat_messages_via_audio_media_id: { select: { outing_id: true }, take: 1 },
  place_images_via_media_asset_id: {
    where: { publication_status: "published" }, select: { place_id: true }, take: 1,
  },
} satisfies Prisma.media_assetsInclude;
type MediaAssetRow = Prisma.media_assetsGetPayload<{include: typeof relations}>;

function r2Asset(row: MediaAssetRow): MediaAsset {
  const { bucket, object_key, purpose, file_size } = row;
  if (row.storage_type !== "r2" || !bucket || !object_key) {
    throw new NotFoundError("Media asset");
  }
  return {
    id: row.id, bucket, object_key,
    mime_type: row.mime_type, file_size: file_size === null ? null : Number(file_size),
    purpose: purpose === "place_image" || purpose === "brand_logo" || purpose === "brand_cover" ? "place" : purpose,
    visibility: row.visibility, status: row.status, owner_id: row.owner_user_id,
    user_id: row.users_via_profile_media_id[0]?.id ?? null,
    group_id: row.groups_via_profile_media_id[0]?.id ?? null,
    outing_id: row.outings_via_cover_media_id[0]?.id ??
      row.chat_messages_via_audio_media_id[0]?.outing_id ??
      null,
    place_id: row.place_images_via_media_asset_id[0]?.place_id ?? null,
    created_at: row.created_at, updated_at: row.updated_at, verified_at: row.verified_at,
    upload_expires_at: row.upload_expires_at,
  };
}

const r2 = { storage_type: "r2" } satisfies Prisma.media_assetsWhereInput;

export class MediaDatasource {
  async create({ owner_id, purpose, file_size, ...data }: CreateUploadInput): Promise<MediaAsset> {
    return r2Asset(await prisma.media_assets.create({
      data: { ...data, storage_type: "r2", status: "pending", owner_user_id: owner_id,
        purpose: purpose === "place" ? "place_image" : purpose, file_size: BigInt(file_size) },
      include: relations,
    }));
  }

  async findById(id: string): Promise<MediaAsset | null> {
    const row = await prisma.media_assets.findUnique({ where: { id, ...r2 }, include: relations });
    return row ? r2Asset(row) : null;
  }

  async findByObjectKey(objectKey: string): Promise<MediaAsset | null> {
    const rows = await prisma.media_assets.findMany({ where: { object_key: objectKey, ...r2 }, take: 2, include: relations });
    return rows.length === 1 && rows[0] ? r2Asset(rows[0]) : null;
  }

  /**
   * Re-issue state for a pending asset: refresh upload expiry. Rows are never
   * re-used after confirm so a replaced upload cannot hijack a ready object.
   */
  async refreshUploadExpiry(id: string, uploadExpiresAt: Date): Promise<MediaAsset> {
    return r2Asset(await prisma.media_assets.update({
      where: { id, status: "pending", ...r2 },
      data: { upload_expires_at: uploadExpiresAt },
      include: relations,
    }));
  }

  async markVerified(id: string, object: VerifiedMediaObject, verifiedAt: Date): Promise<MediaAsset> {
    return r2Asset(await prisma.media_assets.update({
      where: { id, status: "pending", upload_expires_at: { gt: verifiedAt }, ...r2 },
      data: {
        ...object,
        file_size: BigInt(object.file_size),
        status: "ready",
        verified_at: verifiedAt,
        upload_expires_at: null,
      },
      include: relations,
    }));
  }

  async markFailed(id: string): Promise<MediaAsset> {
    return r2Asset(await prisma.media_assets.update({
      where: { id, status: "pending", ...r2 },
      data: { status: "failed" },
      include: relations,
    }));
  }

  /**
   * Attach the asset to an entity. Only one link column is set per purpose;
   * the others are cleared so an asset cannot be linked twice.
   */
  linkToEntity(
    id: string,
    link: { user_id?: string; group_id?: string; outing_id?: string; place_id?: string },
  ): Promise<MediaAsset> {
    return prisma.$transaction(async tx => {
      const row = await tx.media_assets.findUnique({ where: { id, status: "ready", ...r2 }, include: relations });
      if (!row || !row.owner_user_id) throw new NotFoundError("Media asset");
      if (link.user_id && row.purpose === "profile" && link.user_id === row.owner_user_id) {
        await tx.users.update({ where: { id: link.user_id }, data: { profile_media_id: id } });
      } else if (link.group_id && row.purpose === "group") {
        await tx.groups.update({ where: { id: link.group_id, owner_id: row.owner_user_id }, data: { profile_media_id: id } });
      } else {
        throw new ConflictError("Attach catalog media through its entity");
      }
      return r2Asset(await tx.media_assets.findUniqueOrThrow({where: {id}, include: relations }));
    });
  }

  async delete(id: string): Promise<MediaAsset> {
    return r2Asset(await prisma.media_assets.delete({ where: { id, ...r2 }, include: relations }));
  }

  beginDeletion(id: string, ownerId?: string): Promise<MediaAsset> {
    return prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM media_assets WHERE id=${id}::uuid FOR UPDATE`;
      const asset = await tx.media_assets.findUnique({
        where: { id, ...r2, ...(ownerId !== undefined && { owner_user_id: ownerId }) },
        include: relations,
      });
      if (!asset) throw new NotFoundError("Media asset");
      if (asset.upload_expires_at && asset.upload_expires_at > new Date()) {
        throw new ConflictError("Wait for the upload URL to expire before deleting this media");
      }
      if (ownerId === undefined && asset.status === "ready") {
        throw new ConflictError("Asset was confirmed before cleanup");
      }
      const catalogReferenced = await tx.media_assets.count({ where: { id, OR: [
        { place_images_via_media_asset_id: { some: { publication_status: "published" } } },
        { brand_assets_via_media_asset_id: { some: {} } },
        { outings_via_cover_media_id: { some: {} } },
        { outing_vote_options_via_cover_media_id: { some: {} } },
        { chat_messages_via_audio_media_id: { some: {} } },
      ] } });
      const [reviewReference] = await tx.$queryRaw<{ attached: boolean }[]>`
        SELECT EXISTS(SELECT FROM place_review_images WHERE media_asset_id=${id}::uuid) AS attached`;
      if (catalogReferenced || reviewReference?.attached)
        throw new ConflictError("Detach the media reference before deleting this asset");
      await tx.users.updateMany({ where: { profile_media_id: id }, data: { profile_media_id: null } });
      await tx.groups.updateMany({ where: { profile_media_id: id }, data: { profile_media_id: null } });
      await tx.place_images.deleteMany({ where: { media_asset_id: id } });
      return r2Asset(await tx.media_assets.update({ where: { id }, data: { status: "archived" }, include: relations }));
    });
  }

  /** Pending rows whose upload window elapsed (orphan intents). */
  async findExpiredPending(limit: number): Promise<MediaAsset[]> {
    return (await prisma.media_assets.findMany({
      where: { status: "pending", upload_expires_at: { lt: new Date() }, ...r2 },
      take: limit,
      orderBy: { created_at: "asc" },
      include: relations,
    })).map(r2Asset);
  }

  /** Failed rows ready for object + row cleanup. */
  async findFailed(limit: number): Promise<MediaAsset[]> {
    return (await prisma.media_assets.findMany({
      where: { status: { in: ["failed","archived"] }, ...r2,
        OR: [{ upload_expires_at: null }, { upload_expires_at: { lt: new Date() } }] },
      take: limit,
      orderBy: { updated_at: "asc" },
      include: relations,
    })).map(r2Asset);
  }
}

export type { MediaPurpose, MediaStatus };
