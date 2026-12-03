import type {
  CreatePlaceImageInput,
  CreatePlaceInput,
  CreatePlacePriceInput,
  FindNearbyPlacesInput,
  NearbyPlace,
  Place,
  PlaceHour,
  PlaceImage,
  PlacePrice,
  UpdatePlaceInput,
  UpsertPlaceHourInput,
} from "../../types/places/place.types.js";

export interface IPlaceRepository {
  findById(id: string): Promise<Place | null>;
  findMany(): Promise<Place[]>;
  findFeatured(): Promise<Place[]>;
  findNearby(opts: FindNearbyPlacesInput): Promise<NearbyPlace[]>;
  create(data: CreatePlaceInput, curatorId?: string): Promise<Place>;
  update(id: string, data: UpdatePlaceInput, curatorId?: string): Promise<Place>;
  delete(id: string): Promise<Place>;

  listHours(placeId: string): Promise<PlaceHour[]>;
  upsertHour(data: UpsertPlaceHourInput): Promise<PlaceHour>;
  deleteHour(placeId: string, id: string): Promise<PlaceHour>;

  listImages(placeId: string): Promise<PlaceImage[]>;
  createImage(data: CreatePlaceImageInput, curatorId?: string): Promise<PlaceImage>;
  deleteImage(placeId: string, id: string): Promise<PlaceImage>;

  listPrices(placeId: string): Promise<PlacePrice[]>;
  createPrice(data: CreatePlacePriceInput): Promise<PlacePrice>;
  deletePrice(placeId: string, id: string): Promise<PlacePrice>;
}
