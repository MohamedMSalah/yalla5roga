import type { RoutingHealth, RoutingProvider } from "../../types/routing/routing-provider.js";
import { RoutingCacheService } from "./routing-cache.service.js";

export class RoutingHealthService {
  private readonly graphCache = new RoutingCacheService<Omit<RoutingHealth, "transitTiles"> | null>(0, 1, () => false);
  private readonly transitCache = new RoutingCacheService<boolean | null>(60_000, 1, value => value !== null);

  constructor(private readonly provider: RoutingProvider) {}

  async check(options: { transit?: boolean; signal?: AbortSignal } = {}): Promise<RoutingHealth | null> {
    const { signal, transit } = options;
    const graph = (await this.graphCache.resolve(["graph"], async (_, shared) => {
      try {
        return new Map([["graph", await this.provider.graph(shared)]]);
      } catch {
        return new Map([["graph", null]]);
      }
    }, signal)).get("graph") ?? null;
    if (!graph) return null;
    const transitTiles = transit ? (await this.transitCache.resolve([graph.graphVersion], async (_, shared) => {
      try {
        return new Map([[graph.graphVersion, await this.provider.transitTiles(shared)]]);
      } catch {
        return new Map([[graph.graphVersion, null]]);
      }
    }, signal)).get(graph.graphVersion) ?? null : null;
    return { ...graph, transitTiles };
  }
}
