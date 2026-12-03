import { CatalogRepository } from "../../repositories/places/catalog.repository.js";
import { NotFoundError } from "../../utils/errors.js";

export class GetPlaceUseCase {
  constructor(
    private readonly places: Pick<CatalogRepository, "byId"> = new CatalogRepository(),
  ) {}

  async execute(id: string) {
    const place = await this.places.byId(id);
    if (!place) throw new NotFoundError("Place");
    return place;
  }
}
