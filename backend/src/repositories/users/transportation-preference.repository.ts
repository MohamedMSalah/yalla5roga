import { prisma } from "../../config/database.js";
import type { TransportationPreferences, SavedTransportationPreference } from "../../types/users/transportation.types.js";
import type { StartingLocationSelection } from "../../types/users/saved-location.types.js";
import { NotFoundError } from "../../utils/errors.js";

const accountFields = { default_transport_mode: true } as const;
const locationFields = { preferred_transport_mode: true } as const;

export class TransportationPreferenceRepository {
  constructor(private readonly db = prisma) {}

  async get(userId: string): Promise<TransportationPreferences> {
    const preferences = await this.db.users.findUnique({ where: { id: userId, status: "active" }, select: accountFields });
    if (!preferences) throw new NotFoundError("User");
    return { default_transportation_mode: preferences.default_transport_mode };
  }

  async update(userId: string, input: TransportationPreferences): Promise<TransportationPreferences> {
    const row = await this.db.users.update({ where: { id: userId, status: "active" },
      data: { default_transport_mode: input.default_transportation_mode }, select: accountFields });
    return { default_transportation_mode: row.default_transport_mode };
  }

  async getForLocation(userId: string, selection: StartingLocationSelection): Promise<SavedTransportationPreference> {
    const id = selection.referenceId;
    const location = selection.source === "saved_location"
      ? await this.db.saved_locations.findUnique({
        where: { user_id_id: { user_id: userId, id } }, select: locationFields,
      })
      : await this.db.saved_places.findUnique({
        where: { user_id_place_id: { user_id: userId, place_id: id } }, select: locationFields,
      });
    if (!location) throw new NotFoundError("Saved location source");
    return { preferred_transportation_mode: location.preferred_transport_mode };
  }

  async updateBookmark(userId: string, placeId: string, input: SavedTransportationPreference): Promise<SavedTransportationPreference> {
    const row = await this.db.saved_places.update({
      where: { user_id_place_id: { user_id: userId, place_id: placeId } },
      data: { preferred_transport_mode: input.preferred_transportation_mode },
      select: locationFields,
    });
    return { preferred_transportation_mode: row.preferred_transport_mode };
  }
}
