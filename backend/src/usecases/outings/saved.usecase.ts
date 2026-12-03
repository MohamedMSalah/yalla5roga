import { assertOutingAccess, outingAccessWhere } from "../../services/outings/outing-access.js";
import { prisma } from "../../config/database.js";
import type { IOutingRepository } from "../../repositories/outings/i-outing.repository.js";
import { OutingRepository } from "../../repositories/outings/outing.repository.js";
import type { Outing, SavedOuting } from "../../types/outings/outing.types.js";
import { entityImageSelect, entityImageUrl } from "../../services/media/entity-image.js";

export type SavedOutingWithDetails = SavedOuting & {
  outing: {
    id: string;
    title: string;
    image_url: string;
    occasion: Outing["occasion"];
    location_name: string | null;
    location_area: string | null;
    location_latitude: number | null;
    location_longitude: number | null;
  } | null;
};

export class ListSavedOutingsUseCase {
  async execute(userId: string): Promise<SavedOutingWithDetails[]> {
    const rows = await prisma.saved_outings.findMany({
      where: {
        user_id: userId,
        outings_ref: outingAccessWhere(userId),
      },
      include: {
        outings_ref: {
          select: {
            id: true,
            title: true,
            media_assets_ref: { select: entityImageSelect },
            occasion: true,
            location_name: true,
            location_area_name: true,
            location_latitude: true,
            location_longitude: true,
          },
        },
      },
      orderBy: { saved_at: "desc" },
    });

    return rows.map(({outings_ref: outing, ...row}) => ({
      user_id: row.user_id,
      outing_id: row.outing_id,
      saved_at: row.saved_at,
      outing: {
        id: outing.id, title: outing.title, image_url: entityImageUrl(outing.media_assets_ref) ?? "",
        occasion: outing.occasion, location_name: outing.location_name, location_area: outing.location_area_name,
        location_latitude: outing.location_latitude, location_longitude: outing.location_longitude,
      },
    }));
  }
}

export class SaveOutingUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(userId: string, outingId: string): Promise<SavedOuting> {
    await assertOutingAccess(outingId, userId);
    return this.outings.saveOuting(userId, outingId);
  }
}

export class UnsaveOutingUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  execute(userId: string, outingId: string): Promise<SavedOuting> {
    return this.outings.unsaveOuting(userId, outingId);
  }
}
