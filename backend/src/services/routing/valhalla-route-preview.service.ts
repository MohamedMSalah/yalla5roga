import { getValhallaConfig } from "../../config/valhalla.js";
import { routingCapabilities } from "../../types/users/transportation.types.js";
import { ReachableRegionService } from "./reachable-region.service.js";
import { RouteService } from "./route.service.js";
import { UnavailableRoutePreviewService, type RoutePreviewService } from "./route-preview.service.js";
import { RoutingHealthService } from "./routing-health.service.js";
import { TravelMatrixService } from "./travel-matrix.service.js";
import { ValhallaClient } from "./valhalla-client.js";
import { ValhallaRoutingProvider } from "./valhalla-routing.provider.js";

function createRoutingServices() {
  const config = getValhallaConfig();
  if (!config) return {
    health: null,
    route: new UnavailableRoutePreviewService(),
    matrix: new TravelMatrixService(null, null, 0),
    regions: new ReachableRegionService(null, null),
  };
  const provider = new ValhallaRoutingProvider(new ValhallaClient(config), config.matrixBatchSize);
  const health = new RoutingHealthService(provider);
  return {
    health,
    route: new RouteService(provider, health, config.cacheTtlSeconds),
    matrix: new TravelMatrixService(provider, health, config.cacheTtlSeconds),
    regions: new ReachableRegionService(provider, health, config.maxConcurrentRequests),
  };
}

let services: ReturnType<typeof createRoutingServices> | undefined;
const routingServices = () => services ??= createRoutingServices();

export function getRoutingHealthService() {
  return routingServices().health;
}

export function getRoutePreviewService(): RoutePreviewService {
  return routingServices().route;
}

export function getTravelMatrixService(): TravelMatrixService {
  return routingServices().matrix;
}

export function getReachableRegionService(): ReachableRegionService {
  return routingServices().regions;
}

export function configuredRoutingCapabilities(signal?: AbortSignal) {
  const route = routingServices().route;
  return route instanceof RouteService ? route.configuredCapabilities(signal) : routingCapabilities;
}
