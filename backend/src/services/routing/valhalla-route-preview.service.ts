import { getValhallaConfig } from "../../config/valhalla.js";
import { routingCapabilities } from "../../types/users/transportation.types.js";
import { RouteService } from "./route.service.js";
import { UnavailableRoutePreviewService, type RoutePreviewService } from "./route-preview.service.js";
import { RoutingHealthService } from "./routing-health.service.js";
import { TravelMatrixService } from "./travel-matrix.service.js";
import { ValhallaClient } from "./valhalla-client.js";
import { ValhallaRoutingProvider } from "./valhalla-routing.provider.js";

function createRoutingServices() {
  const config = getValhallaConfig();
  if (!config) return {
    client: null, health: null, transit: null,
    route: new UnavailableRoutePreviewService(),
    matrix: new TravelMatrixService(null, null, 0),
  };
  const client = new ValhallaClient(config);
  const provider = new ValhallaRoutingProvider(client, config.matrixBatchSize);
  const health = new RoutingHealthService(provider);
  return {
    client, health, transit: { health, provider },
    route: new RouteService(provider, health, config.cacheTtlSeconds),
    matrix: new TravelMatrixService(provider, health, config.cacheTtlSeconds),
  };
}

let services: ReturnType<typeof createRoutingServices> | undefined;
const routingServices = () => services ??= createRoutingServices();

export function getValhallaClient(): ValhallaClient | null {
  return routingServices().client;
}

export function getRoutingHealthService() {
  return routingServices().health;
}

export function getRoutePreviewService(): RoutePreviewService {
  return routingServices().route;
}

export function getTravelMatrixService(): TravelMatrixService {
  return routingServices().matrix;
}

export function configuredRoutingCapabilities(signal?: AbortSignal) {
  const route = routingServices().route;
  return route instanceof RouteService ? route.configuredCapabilities(signal) : routingCapabilities;
}

export function getValhallaTransitServices() {
  return routingServices().transit;
}
