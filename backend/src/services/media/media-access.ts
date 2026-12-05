import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import type { MediaAsset, MediaPurpose } from "../../types/media/media.types.js";
import { ForbiddenError, NotFoundError } from "../../utils/errors.js";
import { isPlaceCurator } from "../auth/place-curator.js";
import { assertEligibleVoter } from "../outings/outing-participants.js";

/**
 * Media access policy.
 *
 * Upload authorization (who may create an asset for a purpose):
 * - profile → the authenticated user (self avatar)
 * - group   → the group owner
 * - outing  → the outing creator
 * - place   → a place curator (`PLACES_CURATOR_UIDS`, fail-closed)
 * - chat    → any outing participant (attachment inside their outing)
 *
 * View authorization (who may receive a URL):
 * - public assets → any authenticated caller (public ones also live on the CDN)
 * - linked profile avatar → authenticated callers
 * - group/outing/chat → participants of the linked entity
 * - otherwise → the owner only
 */
export async function assertCanUploadPurpose(input: {
  purpose: MediaPurpose;
  entityId: string | null;
  uid: string;
}): Promise<void> {
  const { purpose, entityId, uid } = input;

  switch (purpose) {
    case "profile":
      return;
    case "group": {
      // Without an entity the asset is an unattached private upload: attach
      // permission is enforced when a group create/update persists the ref.
      if (!entityId) return;
      const group = await prisma.groups.findUnique({
        where: { id: entityId },
        select: { owner_id: true },
      });
      if (!group) throw new NotFoundError("Group");
      if (group.owner_id !== uid) {
        throw new ForbiddenError("Only the group owner can upload group media");
      }
      return;
    }
    case "outing": {
      if (!entityId) return;
      const outing = await prisma.outings.findUnique({ where: { id: entityId } });
      if (!outing) throw new NotFoundError("Outing");
      if (outing.created_by !== uid) {
        throw new ForbiddenError("Only the outing creator can upload outing media");
      }
      return;
    }
    case "chat": {
      if (!entityId) throw new ForbiddenError("outingId is required for chat media");
      const outing = await prisma.outings.findUnique({ where: { id: entityId } });
      if (!outing) throw new NotFoundError("Outing");
      await assertEligibleVoter(outing, uid);
      return;
    }
    case "place":
      // Catalog media follows the same curator allowlist as the place catalog
      // APIs. Without this, any authenticated user could mint public objects
      // under the `places/` prefix and attach them through a later catalog write.
      if (!isPlaceCurator(uid)) {
        throw new ForbiddenError("Place media requires a curator account");
      }
      return;
    case "review": {
      if (!entityId) throw new ForbiddenError("Place ID is required for review photos");
      const place = await prisma.places.findUnique({ where: { id: entityId }, select: { id: true } });
      if (!place) throw new NotFoundError("Place");
      return;
    }
  }
}

export async function canViewMedia(
  asset: MediaAsset,
  uid: string | null,
): Promise<boolean> {
  if (uid && asset.owner_id === uid) return true;
  if (asset.purpose === "review") {
    const [row] = await prisma.$queryRaw<{ allowed: boolean }[]>`
      SELECT EXISTS (
        SELECT FROM place_review_images i
        JOIN place_reviews r ON r.id=i.review_id
        JOIN users u ON u.id=r.user_id
        WHERE i.media_asset_id=${asset.id}::uuid
          AND r.moderation_status='visible' AND u.status='active'
          ${uid ? Prisma.sql`AND NOT EXISTS (SELECT FROM place_review_blocks b
            WHERE b.viewer_id=${uid} AND b.author_id=r.user_id)` : Prisma.empty}
      ) AS allowed`;
    return row?.allowed ?? false;
  }
  if (!uid) return false;
  if (asset.visibility === "public" && asset.purpose === "place") {
    const [row] = await prisma.$queryRaw<{ allowed: boolean }[]>`
      SELECT EXISTS (
        SELECT FROM media_provenance r
        WHERE r.media_asset_id=${asset.id}::uuid AND r.rights_status='approved' AND r.availability_status='available'
          AND (EXISTS (
            SELECT FROM place_images i JOIN discoverable_places p ON p.id=i.place_id
            WHERE i.media_asset_id=r.media_asset_id AND i.identity_status='verified' AND i.publication_status='published'
          ) OR EXISTS (
            SELECT FROM brand_assets a JOIN brands b ON b.id=a.brand_id
            JOIN brand_markets bm ON bm.brand_id=b.id
            JOIN countries c ON c.id=bm.country_id
            WHERE a.media_asset_id=r.media_asset_id AND a.is_active AND a.identity_status='verified'
              AND b.is_active AND bm.is_active AND c.is_active AND (a.country_id IS NULL OR a.country_id=c.id)
          ))
      ) AS allowed`;
    return row?.allowed ?? false;
  }

  if (asset.purpose === "profile") return asset.user_id !== null && asset.user_id === asset.owner_id;

  if (asset.group_id) {
    const membership = await prisma.group_members.findUnique({
      where: { group_id_user_id: { group_id: asset.group_id, user_id: uid } },
      select: { group_id: true },
    });
    if (membership) return true;
  }

  if (asset.outing_id) {
    const outing = await prisma.outings.findUnique({ where: { id: asset.outing_id } });
    if (outing) {
      try {
        await assertEligibleVoter(outing, uid);
        return true;
      } catch {
        return false;
      }
    }
  }

  return false;
}

export async function assertCanViewMedia(
  asset: MediaAsset,
  uid: string | null,
): Promise<void> {
  if (!(await canViewMedia(asset, uid))) {
    throw new ForbiddenError("You do not have access to this media");
  }
}
