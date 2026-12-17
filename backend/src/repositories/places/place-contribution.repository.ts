import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import type { Contribution, ContributionPage, Decision } from "../../validators/places/place-contribution.validator.js";
import { AppError, ConflictError, ForbiddenError, NotFoundError, ValidationError } from "../../utils/errors.js";

type Receipt = { id: string; kind: string; status: string; createdAt: Date; reviewedAt: Date | null };
const receipt = Prisma.sql`id, kind, status, created_at AS "createdAt", reviewed_at AS "reviewedAt"`;

async function lockAccount(tx: Prisma.TransactionClient, uid: string) {
  const [user] = await tx.$queryRaw<{ id: string }[]>`SELECT id FROM users WHERE id=${uid} AND status='active' FOR UPDATE`;
  if (!user) throw new ForbiddenError("Active account required");
}

export class PlaceContributionRepository {
  submit(uid: string, submission: Contribution, fingerprint: string) {
    return prisma.$transaction(async tx => {
      // Serialize the rolling quota across instances and race safely with account erasure.
      await lockAccount(tx, uid);
      const [recent] = await tx.$queryRaw<{count:number; repeated:boolean}[]>`
        SELECT count(*)::int AS count, bool_or(fingerprint=${fingerprint}) AS repeated
        FROM place_contributions WHERE submitted_by=${uid} AND created_at > now() - interval '24 hours'`;
      if (recent.count >= 10) throw new AppError(429, "Daily contribution limit reached");
      if (recent.repeated) throw new ConflictError("Already submitted");
      const placeId = submission.kind === "new_place" ? null : submission.placeId;
      const duplicateOf = submission.kind === "duplicate" ? submission.duplicateOf : null;
      if (submission.kind === "new_place") {
        const categories = await tx.$queryRaw<{id:string}[]>`
          SELECT k.id FROM place_categories k JOIN category_groups cg ON cg.id=k.category_group_id
          WHERE k.id=${submission.categoryId} AND k.is_active AND cg.is_active`;
        if (!categories.length) throw new ValidationError("Unknown or inactive category");
      } else {
        const ids = duplicateOf ? [placeId, duplicateOf] : [placeId];
        const places = await tx.$queryRaw<{id:string}[]>`
          SELECT id FROM discoverable_places WHERE id=ANY(${ids}::uuid[])`;
        if (places.length !== ids.length) throw new NotFoundError("Public branch");
      }
      const [row] = await tx.$queryRaw<Receipt[]>`
        INSERT INTO place_contributions(submitted_by,kind,owner_claim,place_id,duplicate_of,evidence,fingerprint)
        VALUES (${uid},${submission.kind},${submission.ownerClaim},${placeId}::uuid,${duplicateOf}::uuid,
          ${JSON.stringify(submission)}::jsonb,${fingerprint})
        ON CONFLICT DO NOTHING RETURNING ${receipt}`;
      if (!row) throw new ConflictError("Already submitted");
      return row;
    });
  }

  async list(uid: string, { cursor, limit }: ContributionPage, queue: boolean) {
    const scope = queue ? Prisma.sql`status='pending' AND submitted_by<>${uid}` : Prisma.sql`submitted_by=${uid}`;
    const after = cursor ? Prisma.sql`AND (created_at,id) > (
      SELECT created_at,id FROM place_contributions WHERE id=${cursor}::uuid
        AND ${queue ? Prisma.sql`submitted_by<>${uid}` : scope})` : Prisma.empty;
    const rows = await prisma.$queryRaw<Receipt[]>`
      SELECT ${receipt}, evidence FROM place_contributions WHERE ${scope} ${after}
      ORDER BY created_at,id LIMIT ${limit + 1}`;
    return { items: rows.slice(0, limit), nextCursor: rows.length > limit ? rows[limit - 1].id : null };
  }

  decide(uid: string, id: string, decision: Decision) {
    return prisma.$transaction(async tx => {
      await lockAccount(tx, uid);
      const [row] = await tx.$queryRaw<Receipt[]>`
        UPDATE place_contributions SET status=${decision.status}, reviewed_by=${uid}, reviewed_at=clock_timestamp(),
          reason=${decision.reason} WHERE id=${id}::uuid AND submitted_by<>${uid} AND status='pending'
        RETURNING ${receipt}`;
      if (!row) throw new ConflictError("No pending contribution by another account");
      return row;
    });
  }
}
