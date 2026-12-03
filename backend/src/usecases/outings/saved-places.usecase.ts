import type { IOutingRepository } from "../../repositories/outings/i-outing.repository.js";
import { OutingRepository } from "../../repositories/outings/outing.repository.js";
import type { SavedPlace } from "../../types/outings/outing.types.js";
import { NotFoundError } from "../../utils/errors.js";
import { CatalogRepository } from "../../repositories/places/catalog.repository.js";

export class ListSavedPlacesUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(userId: string) {
    return this.outings.listSavedPlacesByUser(userId);
  }
}

export class SavePlaceUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(userId: string, placeId: string): Promise<SavedPlace> {
    const place = await new CatalogRepository().byId(placeId);
    if (!place) throw new NotFoundError("Place");
    return this.outings.savePlace(userId, placeId);
  }
}

export class UnsavePlaceUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  execute(userId: string, placeId: string): Promise<SavedPlace> {
    return this.outings.unsavePlace(userId, placeId);
  }
}
