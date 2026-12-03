import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "../src/config/database.js";
import { getValhallaConfig } from "../src/config/valhalla.js";
import { MeetupSpatialRepository } from "../src/repositories/meetups/meetup-spatial.repository.js";
import { MeetupCandidateFilterService } from "../src/services/meetups/meetup-candidate-filter.service.js";
import { MeetupNetworkSearchService, type MeetupContour } from "../src/services/meetups/meetup-network-search.service.js";
import { ReachableRegionService } from "../src/services/routing/reachable-region.service.js";
import { RoutingHealthService } from "../src/services/routing/routing-health.service.js";
import { TravelMatrixService } from "../src/services/routing/travel-matrix.service.js";
import { ValhallaClient } from "../src/services/routing/valhalla-client.js";
import { ValhallaRoutingProvider } from "../src/services/routing/valhalla-routing.provider.js";
import type { DiscoveryStage } from "../src/types/meetups/meetup-discovery.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import type { RoutingParticipant } from "../src/types/routing/routing-provider.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { createFixturePlaces } from "./support/meetups-v2-fixtures.js";

test("live Smart Meetup expands an empty intersection and ranks reachable Cairo and Giza branches with PostGIS",
  { skip: !isolatedDatabase || !process.env.YALLA_TEST_VALHALLA_URL, timeout: 60_000 }, async () => {
    const config = getValhallaConfig({ VALHALLA_ENABLED: "true", VALHALLA_BASE_URL: process.env.YALLA_TEST_VALHALLA_URL,
      VALHALLA_TIMEOUT_MS: "15000", VALHALLA_MAX_CONCURRENT_REQUESTS: "2" })!;
    const provider = new ValhallaRoutingProvider(new ValhallaClient(config), config.matrixBatchSize);
    const health = new RoutingHealthService(provider);
    const reachable = new ReachableRegionService(provider, health);
    const matrix = new TravelMatrixService(provider, health, config.cacheTtlSeconds);
    const search = new MeetupNetworkSearchService(() => reachable, () => matrix, undefined,
      { contours: [1, 15, 35], candidateLimit: 20, candidateBatch: 10, maxParticipants: 6 });
    const spatial = new MeetupSpatialRepository();
    const catalog = new MeetupCandidateFilterService();
    const scope = randomUUID();
    const cairo = randomUUID(), giza = randomUUID(), outside = randomUUID();
    const rollback = new Error("rollback isolated routing and spatial test data");
    await assert.rejects(prisma.$transaction(async tx => {
      const country = await tx.countries.findUniqueOrThrow({ where: { iso2: "EG" }, select: { id: true } });
      const venues = [
        { id: cairo, latitude: 30.04435, longitude: 31.2347, search_region_id: "EG-C", district: `${scope}-Tahrir` },
        { id: giza, latitude: 30.03713, longitude: 31.21471, search_region_id: "EG-GZ", district: `${scope}-Dokki` },
        { id: outside, latitude: 30.15, longitude: 31.17, search_region_id: "EG-GZ", district: `${scope}-Dokki` },
      ];
      await createFixturePlaces(tx, venues.map(row => ({ ...row, name: `Routing fixture ${row.id}` })));
      const branch = await tx.brands.create({ data: { name: scope, normalized_name: scope,
        identity_key: `test:${scope}`, verification_status: "verified" } });
      await tx.brand_markets.create({ data: { brand_id: branch.id, country_id: country.id } });
      await tx.places.updateMany({ where: { id: { in: [cairo, giza] } }, data: { brand_id: branch.id } });
      const places = await tx.places.findMany({ where: { id: { in: [cairo, giza] } }, select: {
        area_id: true, areas_ref: { select: { governorate_id: true } },
      } });
      const preferences = { ...defaultMeetupPreferences(), countryId: country.id, areaIds: places.map(row => row.area_id),
        governorateIds: places.map(row => row.areas_ref.governorate_id) };
      assert.equal(new Set(preferences.governorateIds).size, 2);
      const participants: RoutingParticipant[] = [
        { id: "cairo-test", scope, routingAuthorized: true, profile: { mode: "BICYCLE" },
          origin: { latitude: 30.0444, longitude: 31.2357 } },
        { id: "giza-test", scope, routingAuthorized: true, profile: { mode: "CAR" },
          origin: { latitude: 30.0259, longitude: 31.2156 } },
      ];
      const stages: DiscoveryStage[] = [];
      const contours: MeetupContour[] = [];
      const result = await search.search({ participants, preferences, limit: 2, signal: AbortSignal.timeout(40_000),
        captureContours: true, io: {
          intersect: regions => spatial.resolve(tx, regions),
          candidates: (geometry, cap) => catalog.withinSharedArea(tx, preferences, geometry, [], cap, new Date()),
          stage: async stage => { stages.push(stage); },
          contour: contour => contours.push(contour),
        },
      });
      assert.equal(result.failureCode, null);
      assert.equal(contours[0]?.sharedGeometry, null);
      assert.ok(stages.includes("expansion_started"));
      assert.ok(result.geometry && result.iterations >= 2);
      assert.deepEqual(result.ranked.map(row => row.candidate.placeId).sort(), [cairo, giza].sort());
      for (const { candidate, estimates, metrics } of result.ranked) {
        assert.equal(candidate.brandId, branch.id);
        assert.equal(metrics.participantCount, 2);
        assert.ok(metrics.averageTravelTimeSeconds > 0 && metrics.averageTravelDistanceMeters > 0);
        assert.deepEqual(estimates.map(estimate => estimate.transportation_mode), ["BICYCLE", "CAR"]);
        assert.ok(estimates.every(estimate => estimate.status === "REACHABLE" && estimate.routing_graph_version));
      }
      const sixOrigins: RoutingParticipant[] = [
        ...participants,
        { id: "garden-city-test", scope, routingAuthorized: true, profile: { mode: "WALKING" },
          origin: { latitude: 30.0386, longitude: 31.2291 } },
        { id: "agouza-test", scope, routingAuthorized: true, profile: { mode: "MOTORCYCLE" },
          origin: { latitude: 30.0494, longitude: 31.2078 } },
        { id: "zamalek-test", scope, routingAuthorized: true, profile: { mode: "TAXI" },
          origin: { latitude: 30.0565, longitude: 31.2247 } },
        { id: "abdeen-test", scope, routingAuthorized: true, profile: { mode: "MOTOR_SCOOTER" },
          origin: { latitude: 30.0434, longitude: 31.2472 } },
      ];
      const largerGroup = await search.search({ participants: sixOrigins, preferences, limit: 1, signal: AbortSignal.timeout(35_000),
        io: {
          intersect: regions => spatial.resolve(tx, regions, false),
          candidates: (geometry, cap) => catalog.withinSharedArea(tx, preferences, geometry, [], cap, new Date()),
        },
      });
      assert.ok(largerGroup.geometry && largerGroup.ranked[0], largerGroup.failureCode ?? "Missing routed venue");
      assert.equal(largerGroup.ranked[0].metrics.participantCount, 6);
      assert.equal(new Set(largerGroup.ranked[0].estimates.map(estimate => estimate.transportation_mode)).size, 6);
      throw rollback;
    }, { timeout: 45_000 }), rollback);
  });
