import type { TestContext } from "node:test";
import { prisma } from "../../src/config/database.js";
import { ReachableRegionService } from "../../src/services/routing/reachable-region.service.js";
import { TravelMatrixService } from "../../src/services/routing/travel-matrix.service.js";
import type { RoutingPolygon, TravelEstimate } from "../../src/types/routing/routing-provider.js";
import { isolatedDatabase } from "./isolated-database.js";

export const meetupFixtureGraph = "fixture-v2-graph";
export const cairoGizaReachability: RoutingPolygon = {
  type: "Polygon",
  coordinates: [[[31.05, 29.9], [31.35, 29.9], [31.35, 30.15], [31.05, 30.15], [31.05, 29.9]]],
};

export async function allowMeetupFixtureCategories(ids: readonly string[]) {
  if (!isolatedDatabase) throw new Error("The fixture policy requires an isolated test database");
  const changed = await prisma.$executeRaw`
    UPDATE place_eligibility_policies e
    SET rules = jsonb_set(e.rules, '{allowed_categories}', COALESCE(e.rules -> 'allowed_categories', '[]'::jsonb)
      || to_jsonb(${[...ids]}::text[]))
    FROM countries c WHERE e.country_id = c.id AND c.iso2 = 'EG' AND e.is_active
  `;
  if (changed !== 1) throw new Error("The active Egypt test eligibility policy is missing");
}

export async function removeMeetupFixtureCategories(ids: readonly string[]) {
  if (!isolatedDatabase) throw new Error("The fixture policy requires an isolated test database");
  await prisma.$executeRaw`
    UPDATE place_eligibility_policies e
    SET rules = jsonb_set(e.rules, '{allowed_categories}', COALESCE(e.rules -> 'allowed_categories', '[]'::jsonb) - ${[...ids]}::text[])
    FROM countries c WHERE e.country_id = c.id AND c.iso2 = 'EG' AND e.is_active
  `;
}

export function mockMeetupFixtureRouting(t: TestContext, {
  polygon = cairoGizaReachability,
  beforeMatrix = async (_signal?: AbortSignal) => {},
  unavailable = () => false,
} = {}) {
  const isochrones = t.mock.method(ReachableRegionService.prototype, "calculate", async (
    ...[participants, , signal]: Parameters<ReachableRegionService["calculate"]>
  ): ReturnType<ReachableRegionService["calculate"]> => {
    signal.throwIfAborted();
    return participants.map(() => ({ status: "REACHABLE", value: { geometries: [polygon], graphVersion: meetupFixtureGraph } }));
  });
  const matrices = t.mock.method(TravelMatrixService.prototype, "estimate", async (
    ...[participants, venues, signal]: Parameters<TravelMatrixService["estimate"]>
  ): Promise<TravelEstimate[]> => {
    await beforeMatrix(signal);
    signal?.throwIfAborted();
    const failed = unavailable();
    return participants.flatMap(person => venues.map(venue => ({
      participant_id: person.id, place_id: venue.id, transportation_mode: person.profile?.mode ?? null,
      duration_seconds: failed ? null : person.profile?.mode === "WALKING" ? 200 : 100,
      distance_meters: failed ? null : 500,
      status: failed ? "TEMPORARILY_UNAVAILABLE" : "REACHABLE",
      reason_code: null, estimate_quality: failed ? null : "ESTIMATED",
      calculated_at: new Date().toISOString(), routing_graph_version: failed ? null : meetupFixtureGraph,
    })));
  });
  return { isochrones, matrices };
}
