import type { Prisma } from "@prisma/client";
import { getMediaConfig } from "../../config/media.js";
import { ConflictError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { isMediaReferenceValue } from "../../validators/media/image-url.validator.js";

export const entityImageSelect = { id: true, external_url: true, status: true } satisfies Prisma.media_assetsSelect;

export function entityImageUrl(asset: Prisma.media_assetsGetPayload<{ select: typeof entityImageSelect }> | null) {
  return asset?.status === "ready" ? asset.external_url ?? `media://${asset.id}` : null;
}

export async function resolveEntityImageId(
  tx: Prisma.TransactionClient,
  input: { uid: string; purpose: "profile" | "group"; image: string | null; currentAssetId: string | null; groupId?: string },
): Promise<string | null> {
  const { uid, purpose, image, currentAssetId, groupId } = input;
  if (!image) return null;
  if (isMediaReferenceValue(image)) {
    const id = image.trim().slice("media://".length).toLowerCase();
    const [asset] = await tx.$queryRaw<Array<{ purpose: string; status: string; owner_user_id: string | null }>>`
      SELECT purpose::text, status::text, owner_user_id FROM media_assets WHERE id = ${id}::uuid FOR UPDATE
    `;
    if (!asset) throw new NotFoundError("Media asset");
    if (asset.owner_user_id !== uid) throw new ConflictError("Media asset belongs to another user");
    if (asset.purpose !== purpose || asset.status !== "ready") {
      throw new ValidationError(`Expected a confirmed ${purpose} image`);
    }
    if (purpose === "group" && await tx.groups.findFirst({
      where: { profile_media_id: id, ...(groupId && { id: { not: groupId } }) },
      select: { id: true },
    })) {
      throw new ConflictError("Media asset is already linked to another group");
    }
    return id;
  }

  const url = URL.parse(image);
  if (!url || !["http:", "https:"].includes(url.protocol) || url.username || url.password ||
      url.searchParams.has("X-Amz-Signature") ||
      url.hostname === URL.parse(getMediaConfig().r2.endpoint ?? "")?.hostname) {
    throw new ValidationError(`Use a ${purpose} media reference or an unsigned image URL`);
  }
  const current = currentAssetId && await tx.media_assets.findUnique({
    where: { id: currentAssetId },
    select: { external_url: true, status: true },
  });
  if (current && current.external_url === image && current.status === "ready") return currentAssetId;

  const asset = await tx.media_assets.create({
    data: { storage_type: "external", external_url: image, owner_user_id: uid, purpose, visibility: "private", status: "ready" },
    select: { id: true },
  });
  return asset.id;
}
