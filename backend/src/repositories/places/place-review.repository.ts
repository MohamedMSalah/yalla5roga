import { Prisma, type place_reviews_moderation_status } from "@prisma/client";
import { prisma } from "../../config/database.js";
import type {
  PlaceRatingInput, PlaceReview, ReportReason, ReviewPageKey, ReviewSort,
} from "../../types/places/place-review.types.js";
import { ConflictError, ForbiddenError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { PlaceRatingStatisticsRepository } from "./place-rating-statistics.repository.js";

const reviewProfile = { users_ref: { select: { name: true,
  media_assets_ref: { select: { id: true, external_url: true, status: true } },
} } } satisfies Prisma.place_reviewsInclude;
type ReviewRow = Prisma.place_reviewsGetPayload<{ include: typeof reviewProfile }>;
type ReviewPhoto = { mediaId: string; url: string };

async function reviewImages(db: Prisma.TransactionClient, reviewIds: string[]) {
  if (!reviewIds.length) return new Map<string, ReviewPhoto[]>();
  const rows = await db.$queryRaw<{ review_id: string; media_asset_id: string; url: string }[]>`
    SELECT i.review_id,i.media_asset_id,
      coalesce(m.external_url,'media://' || m.id::text) AS url
    FROM place_review_images i JOIN media_assets m ON m.id=i.media_asset_id
    WHERE i.review_id IN (${Prisma.join(reviewIds.map(id => Prisma.sql`${id}::uuid`))})
      AND m.status='ready'
    ORDER BY i.review_id,i.sort_order,i.id`;
  const photos = new Map<string, ReviewPhoto[]>();
  for (const row of rows) {
    const list = photos.get(row.review_id) ?? [];
    list.push({ mediaId: row.media_asset_id, url: row.url });
    photos.set(row.review_id, list);
  }
  return photos;
}

function serialize(row: ReviewRow, viewerId?: string, moderation = false,
  images: ReviewPhoto[] = []): PlaceReview {
  const isMine = row.user_id === viewerId;
  const avatar = row.users_ref.media_assets_ref;
  return {
    id: row.id, placeId: row.place_id, rating: row.rating, reviewText: row.review_text,
    createdAt: row.created_at, updatedAt: row.updated_at, isMine,
    reviewer: { name: row.users_ref.name, avatarUrl: avatar?.status === "ready"
      ? avatar.external_url ?? `media://${avatar.id}` : null },
    images,
    ...((moderation || isMine) && { moderationStatus: row.moderation_status }),
  };
}

function earlierThan(cursor?: ReviewPageKey) {
  return cursor && {
    OR: [
      { created_at: { lt: cursor.createdAt } },
      { created_at: cursor.createdAt, id: { lt: cursor.id } },
    ],
  };
}

const newestFirst = [{ created_at: "desc" }, { id: "desc" }] as const;
const stats = new PlaceRatingStatisticsRepository();
// V2 stores the composite pair. Present the existing opaque UUID shape
// without exposing a Firebase UID or allocating a second database key.
const blockId = Prisma.sql`overlay(overlay(md5(length(b.viewer_id)::text || ':' || b.viewer_id || b.author_id)
  placing '5' from 13) placing '8' from 17)::uuid`;

async function targetReview(tx: Prisma.TransactionClient, placeId: string, reviewId: string,
  forUpdate = false) {
  const [review] = await tx.$queryRaw<{
    id: string; user_id: string; review_text: string | null; moderation_status: place_reviews_moderation_status;
    has_photo: boolean;
  }[]>`
    SELECT r.id,r.user_id,r.review_text,r.moderation_status,
      EXISTS(SELECT FROM place_review_images i WHERE i.review_id=r.id) AS has_photo
    FROM place_reviews r WHERE r.place_id = ${placeId}::uuid AND r.id = ${reviewId}::uuid
    ${forUpdate ? Prisma.sql`FOR UPDATE OF r` : Prisma.sql`FOR SHARE OF r`}
  `;
  if (!review) throw new NotFoundError("Review");
  return review;
}

export class PlaceReviewRepository {
  async own(placeId: string, userId: string) {
    const row = await prisma.places.findUnique({
      where: { id: placeId },
      select: {
        place_reviews_via_place_id: { where: { user_id: userId }, take: 1, include: reviewProfile },
      },
    });
    if (!row) throw new NotFoundError("Place");
    const own = row.place_reviews_via_place_id[0];
    if (!own) return null;
    const photos = await reviewImages(prisma, [own.id]);
    return serialize(own, userId, false, photos.get(own.id));
  }

  async list(placeId: string, viewerId: string | undefined, limit: number, cursor?: ReviewPageKey,
    sort: ReviewSort = "recent", rating?: number, withPhotos = false) {
    const place = await prisma.places.findUnique({ where: { id: placeId }, select: { id: true } });
    if (!place) throw new NotFoundError("Place");
    const photoExists = Prisma.sql`EXISTS(SELECT FROM place_review_images i WHERE i.review_id=r.id)`;
    const seek = !cursor ? Prisma.empty : sort === "recent"
      ? Prisma.sql`AND (r.created_at,r.id) < (${cursor.createdAt}::timestamptz,${cursor.id}::uuid)`
      : sort === "highest"
      ? Prisma.sql`AND (r.rating < ${cursor.rating} OR
          (r.rating=${cursor.rating} AND (r.created_at,r.id) < (${cursor.createdAt}::timestamptz,${cursor.id}::uuid)))`
      : Prisma.sql`AND (r.rating > ${cursor.rating} OR
          (r.rating=${cursor.rating} AND (r.created_at,r.id) < (${cursor.createdAt}::timestamptz,${cursor.id}::uuid)))`;
    const order = sort === "recent" ? Prisma.sql`r.created_at DESC,r.id DESC`
      : sort === "highest" ? Prisma.sql`r.rating DESC,r.created_at DESC,r.id DESC`
      : Prisma.sql`r.rating ASC,r.created_at DESC,r.id DESC`;
    const keys = await prisma.$queryRaw<{ id: string; created_at: Date; rating: number }[]>`
      SELECT r.id,r.created_at,r.rating FROM place_reviews r
      JOIN users u ON u.id=r.user_id
      WHERE r.place_id=${placeId}::uuid AND r.moderation_status='visible'
        AND u.status='active' AND (r.review_text IS NOT NULL OR ${photoExists})
        ${viewerId ? Prisma.sql`AND NOT EXISTS (SELECT FROM place_review_blocks b
          WHERE b.viewer_id=${viewerId} AND b.author_id=r.user_id)` : Prisma.empty}
        ${rating === undefined ? Prisma.empty : Prisma.sql`AND r.rating=${rating}`}
        ${withPhotos ? Prisma.sql`AND ${photoExists}` : Prisma.empty}
        ${seek}
      ORDER BY ${order} LIMIT ${limit + 1}`;
    const visible = keys.slice(0, limit);
    const rows = await prisma.place_reviews.findMany({
      where: { id: { in: visible.map(row => row.id) } }, include: reviewProfile,
    });
    const byId = new Map(rows.map(row => [row.id, row]));
    const photos = await reviewImages(prisma, visible.map(row => row.id));
    return {
      items: visible.map(key => byId.get(key.id)).filter((row): row is ReviewRow => row !== undefined)
        .map(row => serialize(row, viewerId, false, photos.get(row.id))),
      next: keys.length > limit ? visible[visible.length - 1] : undefined,
    };
  }

  save(placeId: string, userId: string, input: PlaceRatingInput, operation: "upsert" | "update") {
    return prisma.$transaction(async (tx) => {
      const [place] = await tx.$queryRaw<{ eligible: boolean }[]>`
        SELECT EXISTS(SELECT 1 FROM discoverable_places d WHERE d.id=p.id AND d.operational_status IN ('open','unknown')) AS eligible
        FROM places p WHERE p.id = ${placeId}::uuid FOR SHARE OF p
      `;
      if (!place) throw new NotFoundError("Place");
      if (!place.eligible)
        throw new ConflictError("This place is no longer accepting reviews");

      // Native upsert serializes concurrent submissions on the unique owner/branch key.
      const rows = operation === "update"
        ? await tx.$queryRaw<{ id: string }[]>`
            UPDATE place_reviews SET rating = ${input.rating}::smallint,
              review_text = ${input.reviewText}, updated_at = clock_timestamp()
            WHERE place_id = ${placeId}::uuid AND user_id = ${userId} RETURNING id
          `
        : await tx.$queryRaw<{ id: string }[]>`
            INSERT INTO place_reviews(place_id, user_id, rating, review_text, moderation_status)
            VALUES (${placeId}::uuid, ${userId}, ${input.rating}::smallint, ${input.reviewText}, 'visible')
            ON CONFLICT (place_id, user_id) DO UPDATE
              SET rating = excluded.rating, review_text = excluded.review_text, updated_at = clock_timestamp()
            RETURNING id
          `;
      if (!rows[0]) throw new NotFoundError("Rating");
      const reviewId = rows[0].id;
      if (input.imageIds !== undefined) {
        const previous = await tx.$queryRaw<{ media_asset_id: string }[]>`
          SELECT media_asset_id FROM place_review_images
          WHERE review_id=${reviewId}::uuid FOR UPDATE`;
        const requested = input.imageIds;
        if (requested.length) {
          const allowed = await tx.$queryRaw<{ id: string }[]>`
            SELECT id FROM media_assets WHERE id IN (${Prisma.join(requested.map(id => Prisma.sql`${id}::uuid`))})
              AND owner_user_id=${userId} AND purpose='review' AND status='ready' FOR SHARE`;
          if (allowed.length !== requested.length) {
            throw new ValidationError("Review photos must be confirmed uploads owned by the reviewer");
          }
        }
        await tx.$executeRaw`DELETE FROM place_review_images WHERE review_id=${reviewId}::uuid`;
        for (const [order, id] of requested.entries()) {
          await tx.$executeRaw`
            INSERT INTO place_review_images(review_id,media_asset_id,sort_order)
            VALUES (${reviewId}::uuid,${id}::uuid,${order})
            ON CONFLICT (media_asset_id) DO NOTHING`;
        }
        const attached = await tx.$queryRaw<{ media_asset_id: string }[]>`
          SELECT media_asset_id FROM place_review_images WHERE review_id=${reviewId}::uuid`;
        if (attached.length !== requested.length) {
          throw new ConflictError("A review photo is already attached to another review");
        }
        const removed = previous.map(row => row.media_asset_id)
          .filter(id => !requested.includes(id));
        if (removed.length) {
          await tx.$executeRaw`UPDATE media_assets SET status='archived'
            WHERE id IN (${Prisma.join(removed.map(id => Prisma.sql`${id}::uuid`))})
              AND owner_user_id=${userId}`;
        }
      }
      const row = await tx.place_reviews.findUniqueOrThrow({ where: { id: rows[0].id }, include: reviewProfile });
      const photos = await reviewImages(tx, [row.id]);
      return { review: serialize(row, userId, false, photos.get(row.id)), statistics: await stats.get(placeId, tx) };
    });
  }

  async remove(placeId: string, userId: string) {
    return prisma.$transaction(async (tx) => {
      const previous = await tx.$queryRaw<{ media_asset_id: string }[]>`
        SELECT i.media_asset_id FROM place_review_images i JOIN place_reviews r ON r.id=i.review_id
        WHERE r.place_id=${placeId}::uuid AND r.user_id=${userId} FOR UPDATE OF i`;
      await tx.place_reviews.deleteMany({ where: { place_id: placeId, user_id: userId } });
      if (previous.length) {
        await tx.$executeRaw`UPDATE media_assets SET status='archived'
          WHERE id IN (${Prisma.join(previous.map(row => Prisma.sql`${row.media_asset_id}::uuid`))})
            AND owner_user_id=${userId}`;
      }
      return { review: null, statistics: await stats.get(placeId, tx) };
    });
  }

  report(placeId: string, reviewId: string, reporterId: string, reason: ReportReason) {
    return prisma.$transaction(async (tx) => {
      const review = await targetReview(tx, placeId, reviewId);
      if (review.user_id === reporterId) throw new ForbiddenError("You cannot report your own review");

      const where = { review_id_reporter_id: { review_id: review.id, reporter_id: reporterId } };
      const existing = await tx.place_review_reports.findUnique({ where, select: { id: true, status: true } });
      if (existing) return existing;
      if (review.moderation_status !== "visible" || (!review.review_text && !review.has_photo)) throw new NotFoundError("Review");
      await tx.place_review_reports.createMany({
        data: [{ review_id: review.id, reporter_id: reporterId, reason, status: "open" }], skipDuplicates: true,
      });
      return tx.place_review_reports.findUniqueOrThrow({ where, select: { id: true, status: true } });
    });
  }

  block(placeId: string, reviewId: string, viewerId: string) {
    return prisma.$transaction(async (tx) => {
      const review = await targetReview(tx, placeId, reviewId);
      if (review.user_id === viewerId) throw new ForbiddenError("You cannot block yourself");
      if (review.moderation_status !== "visible" || (!review.review_text && !review.has_photo)) throw new NotFoundError("Review");
      await tx.place_review_blocks.createMany({
        data: [{ viewer_id: viewerId, author_id: review.user_id }], skipDuplicates: true,
      });
      const [block] = await tx.$queryRaw<{id: string}[]>`
        SELECT ${blockId} AS id FROM place_review_blocks b WHERE b.viewer_id=${viewerId} AND b.author_id=${review.user_id}`;
      if (!block) throw new NotFoundError("Review block");
      return block;
    });
  }

  async listBlocks(viewerId: string, limit: number, cursor?: ReviewPageKey) {
    const seek = cursor ? Prisma.sql`AND (date_trunc('milliseconds',b.created_at),${blockId}) <
      (${cursor.createdAt}::timestamptz,${cursor.id}::uuid)` : Prisma.empty;
    const rows = await prisma.$queryRaw<{id: string; created_at: Date; name: string}[]>`
      SELECT ${blockId} AS id,b.created_at,u.name
      FROM place_review_blocks b JOIN users u ON u.id=b.author_id
      WHERE b.viewer_id=${viewerId} ${seek}
      ORDER BY date_trunc('milliseconds',b.created_at) DESC,id DESC LIMIT ${limit + 1}`;
    return {
      items: rows.slice(0, limit).map(({ id, name }) => ({ id, name })),
      next: rows.length > limit ? rows[limit - 1] : undefined,
    };
  }

  async unblock(viewerId: string, id: string) {
    await prisma.$executeRaw`DELETE FROM place_review_blocks b WHERE b.viewer_id=${viewerId} AND ${blockId}=${id}::uuid`;
    return { removed: true };
  }

  async reportQueue(limit: number, cursor?: ReviewPageKey) {
    const rows = await prisma.place_review_reports.findMany({
      where: { status: "open", ...earlierThan(cursor) },
      orderBy: [...newestFirst], take: limit + 1,
      select: { id: true, review_id: true, reason: true, status: true, created_at: true,
        place_reviews_ref: { include: reviewProfile } },
    });
    const photos = await reviewImages(prisma, rows.map(row => row.review_id));
    return {
      items: rows.slice(0, limit).map((row) => ({
        id: row.id, reason: row.reason, status: row.status, createdAt: row.created_at,
        review: serialize(row.place_reviews_ref, undefined, true, photos.get(row.review_id)),
      })),
      next: rows.length > limit ? rows[limit - 1] : undefined,
    };
  }

  moderate(placeId: string, reviewId: string, status: place_reviews_moderation_status) {
    return prisma.$transaction(async (tx) => {
      await targetReview(tx, placeId, reviewId, true);
      const review = await tx.place_reviews.update({
        where: { id: reviewId },
        data: { moderation_status: status },
        include: reviewProfile,
      });
      const photos = await reviewImages(tx, [reviewId]);
      if (status === "hidden") {
        await tx.place_review_reports.updateMany({
          where: { review_id: reviewId, status: "open" }, data: { status: "actioned", resolved_at: new Date() },
        });
      }
      return { review: serialize(review, undefined, true, photos.get(reviewId)), statistics: await stats.get(placeId, tx) };
    });
  }

  async dismissReport(id: string) {
    const { count } = await prisma.place_review_reports.updateMany({
      where: { id, status: "open" }, data: { status: "dismissed", resolved_at: new Date() },
    });
    if (!count) {
      const existing = await prisma.place_review_reports.findUnique({ where: { id } });
      if (!existing) throw new NotFoundError("Report");
      if (existing.status !== "dismissed") throw new ConflictError("Report has already been actioned");
    }
    return { id, status: "dismissed" };
  }
}
