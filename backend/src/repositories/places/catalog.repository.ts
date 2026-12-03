import { CatalogDatasource } from "../../datasources/places/catalog.datasource.js";
import type { CatalogQuery } from "../../validators/places/catalog.validator.js";
import { readCatalogChanges } from "../../datasources/places/catalog-changes.datasource.js";
import { encodeChangeCursor, type ChangeCursor } from "../../services/places/catalog-cursor.js";
import { ratingStatistics } from "./place-rating-statistics.repository.js";
import { listVerifiedGeography } from "../geography/verified-geography.js";
import { prisma } from "../../config/database.js";

export class CatalogRepository {
  syncHistory(limit: number, offset: number) {
    return this.source.syncHistory(limit, offset);
  }
  constructor(private readonly source = new CatalogDatasource()) {}
  recommendations(limit: number) { return this.source.recommendations(limit); }
  nearbyRecommendations(limit: number, lat: number, lng: number) {
    return this.source.nearbyRecommendations(limit, lat, lng);
  }
  async byId(id: string) {
    return (await this.byIds([id]))[0] ?? null;
  }
  async byIds(ids: string[]) {
    const unique = [...new Set(ids)];
    const rows = [];
    for (let offset = 0; offset < unique.length; offset += 500) {
      rows.push(...await this.source.byIds(unique.slice(offset, offset + 500)));
    }
    return rows.map(({ rating_row, ...details }) => ({ ...details, rating_statistics: ratingStatistics(rating_row) }));
  }
  async list(q: CatalogQuery) {
    const result = await this.source.list(q);
    return {
      ...result,
      places: result.places.map(({ rating_row, ...row }) => ({
        ...row,
        rating_statistics: ratingStatistics(rating_row),
      })),
    };
  }
  brand(id: string) { return this.source.brand(id); }
  geojson(q: CatalogQuery) { return this.source.geojson(q); }
  categories() {
    return this.source.categories();
  }
  vibes() {
    return this.source.vibes();
  }
  geography() {
    return listVerifiedGeography(prisma);
  }
  changes(cursor: ChangeCursor | "legacy" | null, limit: number) {
    return readCatalogChanges(cursor, limit);
  }
  async version() {
    const current = await this.source.version();
    const { generation, revision } = current;
    return { ...current, cursor: encodeChangeCursor({ generation, revision }) };
  }
}
