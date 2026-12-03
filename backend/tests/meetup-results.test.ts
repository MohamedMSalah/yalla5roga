import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import app from "../src/app.js";
import { prisma } from "../src/config/database.js";
import { locationUsagePolicyVersion } from "../src/types/users/location-privacy.types.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { createFixtureGroups, createFixturePlaces, fixtureRegion } from "./support/meetups-v2-fixtures.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";
import { mockMeetupFixtureRouting } from "./support/meetup-routing-fixture.js";
import { privateRoutingConsentVersion, startingLocationContextConsentVersion } from "../src/types/users/starting-location-override.js";

const sessionPath = "/api/smart-meetups/{sessionId}";
const resultPath = sessionPath + "/results";
const refreshPath = sessionPath + "/calculate";
const calculationPath = sessionPath + "/calculations/{calculationId}";

test("Smart Meetup results enforce scoped access, publication, privacy and stale handoff",
  { skip: !isolatedDatabase, timeout: 60_000 }, async t => {
  mockMeetupFixtureRouting(t);
  const identities = ["owner", "member", "outsider"] as const;
  type Identity = typeof identities[number];
  const users = Object.fromEntries(identities.map(name => [name, "result-" + randomUUID()])) as Record<Identity, string>;
  const firebase = initializeApp({ projectId: "demo-yalla-meetup-results" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async (name: Identity) => ({
    uid: users[name], firebase: { sign_in_provider: "custom" },
  }));
  const groupId = randomUUID();
  const placeIds = Array.from({ length: 8 }, () => randomUUID()).sort();
  const [placeId] = placeIds;
  const gizaId = randomUUID();
  const outsideId = randomUUID();
  const inactiveCity = "EG-TEST";
  const cityTestCategory = "restaurants";
  const location = { latitude: 30.0459, longitude: 31.236 };
  const privateOrigin = { latitude: 30.14682, longitude: 31.21846 };
  const phones = identities.map((_, i) => `+201${i}${randomInt(10000000, 99999999)}`);
  const [owner, member, outsider] = identities.map(name => users[name]);
  try {
    await prisma.users.createMany({ data: identities.map((name, i) => ({
      id: users[name], name, phone: phones[i],
    })) });
    await createFixtureGroups([{ id: groupId, name: "Result fixture", owner, members: [member] }]);
    await prisma.group_invitations.create({ data: {
      group_id: groupId, invitee_user_id: outsider, invited_by_user_id: owner, status: "pending",
      invited_phone: phones[2], expires_at: new Date(Date.now() + 60 * 60_000),
    } });
    await prisma.$transaction(tx => createFixturePlaces(tx, placeIds.map((id, index) => ({
      id, name: "Fixture venue " + index, ...location,
      price_level: index === 7 ? "expensive" : "budget", is_active: index !== 6,
    }))));
    await fixtureRegion(prisma, inactiveCity, "inactive");
    await prisma.$transaction(tx => createFixturePlaces(tx, [
      { id: gizaId, name: "Giza fixture", category_id: cityTestCategory, latitude: 29.9753, longitude: 31.1376 },
      { id: outsideId, name: "Cairo", city: "Cairo", category_id: cityTestCategory, latitude: 31.2001, longitude: 29.9187 },
    ]));
    await prisma.places.update({ where: { id: placeId }, data: { category_id: cityTestCategory } });
    await prisma.place_reviews.createMany({ data: [
      { place_id: placeId, user_id: users.owner, rating: 4, moderation_status: "visible" },
      { place_id: placeId, user_id: users.member, rating: 5, moderation_status: "visible" },
    ] });

    await withApi(app, async base => {
      const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as OpenApi;
      async function call(method: string, path: string, {
        who = "owner", status = 200, sessionId = randomUUID(), calculationId = randomUUID(), body, outingId,
      }: { who?: Identity; status?: number; sessionId?: string; calculationId?: string; body?: unknown; outingId?: string } = {}) {
        const response = await fetch(base + path.replace("{groupId}", groupId)
          .replace("{sessionId}", sessionId).replace("{calculationId}", calculationId).replace("{id}", outingId ?? ""), {
          method, headers: { authorization: "Bearer " + who,
            ...(body === undefined ? {} : { "content-type": "application/json" }) },
          ...(body === undefined ? {} : { body: JSON.stringify(body) }),
        });
        const payload = await response.json();
        assert.equal(response.status, status, JSON.stringify(payload));
        responseAssertion(spec, spec.paths[path][method.toLowerCase()], status, "application/json", payload);
        if (response.ok && !path.startsWith("/api/outings")) {
          assert.equal(response.headers.get("cache-control"), "private, no-store");
        }
        return response.ok ? payload.data : payload;
      }

      const outingPath = "/api/outings";
      const outingRequest = {
        title: "Fixture outing",
        scheduled_at: new Date(Date.now() + 24 * 60 * 60_000).toISOString(),
        vote_deadline_hours: 3,
        group_id: groupId,
      };
      function selection(sessionId: string, calculationId: string, placeIds: string[]) {
        return { session_id: sessionId, calculation_id: calculationId, place_ids: placeIds };
      }
      const fixedRequest = {
        ...outingRequest, create_request_key: randomUUID(),
        location_place_id: placeId, location_name: "Untrusted snapshot",
        location_area: "Untrusted area", location_address: "Untrusted address",
        location_latitude: privateOrigin.latitude, location_longitude: privateOrigin.longitude,
      };
      const create = (body: unknown, status = 201, who: Identity = "owner") =>
        call("POST", outingPath, { body, status, who });

      const quick = await call("POST", "/api/smart-meetups/standalone");
      const sessionId = quick.id as string;
      const group = await call("POST", "/api/groups/{groupId}/smart-meetup");
      for (const path of [resultPath, refreshPath, calculationPath]) {
        const method = path === refreshPath ? "POST" : "GET";
        await call(method, path, { sessionId, who: "member", status: 404 });
        await call(method, path, { sessionId: group.id, who: "outsider", status: 403 });
      }
      assert.equal((await call("GET", resultPath, { sessionId: group.id, who: "member" })).status, "INSUFFICIENT_DATA");

      const baseOptions = { sessionId };
      assert.equal((await call("GET", resultPath, baseOptions)).status, "INSUFFICIENT_DATA");
      const noConsent = await call("POST", refreshPath, baseOptions);
      assert.equal(noConsent.status, "INSUFFICIENT_DATA");
      assert.deepEqual(noConsent.recommendations, []);
      const startingPath = sessionPath + "/my-starting-location";
      const approveRouting = (id: string, who: Identity, point: typeof location) => call("PUT", startingPath, {
        sessionId: id, who, body: { ...point, location_source: "MANUAL_POINT", transportation_mode: "CAR",
          consent_policy_version: startingLocationContextConsentVersion, routing_consent_policy_version: privateRoutingConsentVersion },
      });
      await approveRouting(sessionId, "owner", location);
      const preferencesPath = sessionPath + "/preferences";
      const cityPreferences = { ...quick.preferences, categoryIds: [cityTestCategory] };
      for (const cityIds of [["EG-ZZ"], ["Giza"], [inactiveCity]]) {
        await call("PUT", preferencesPath, { ...baseOptions, status: 400, body: { ...cityPreferences, cityIds } });
      }
      for (const [cityIds, expected] of [
        [["EG-C"], [placeId]],
        [["EG-GZ"], [gizaId]],
        [["EG-C", "EG-GZ"], [placeId, gizaId]],
      ] as const) {
        const session = await call("PUT", preferencesPath, { ...baseOptions, body: { ...cityPreferences, cityIds } });
        assert.deepEqual(session.preferences.cityIds, cityIds);
        const found = await call("POST", refreshPath, baseOptions);
        assert.equal(found.status, "READY");
        assert.equal(found.includedParticipantCount, 1);
        assert.equal(found.sharedGeometry.type, "MultiPolygon");
        assert.deepEqual(found.recommendations.map((row: { placeId: string }) => row.placeId).sort(), [...expected].sort());
        for (const row of found.recommendations) {
          assert.equal(row.place.city.id, row.placeId === placeId ? "EG-C" : "EG-GZ");
          assert.equal(row.discoveryBatchId, found.calculation.id);
        }
        assert.equal(found.discovery.discoveredPlaceCount, expected.length);
        assert.equal(found.discovery.status, "EXHAUSTED");
      }
      const guests = await call("POST", sessionPath + "/participants", {
        ...baseOptions, status: 201, body: { ...location, transportation_mode: "CAR" },
      });
      const participantId = guests.standalone_participants.find((p: { participant_type: string }) =>
        p.participant_type === "MANUAL").id;
      const configured = await call("PUT", sessionPath + "/preferences", {
        ...baseOptions, body: { ...quick.preferences, cityIds: ["EG-C"], budgetLevels: ["AFFORDABLE"] },
      });
      const unavailable = await call("GET", resultPath, baseOptions);
      assert.equal(unavailable.status, "STALE");
      assert.equal(unavailable.inputVersion, configured.input_version);
      assert.deepEqual(unavailable.recommendations, []);
      assert.equal(await prisma.meetup_calculations.count({ where: {
        meetup_session_id: sessionId, input_version: configured.input_version,
      } }), 0);

      const refreshed = await Promise.all([0, 1, 2].map(() => call("POST", refreshPath, baseOptions)));
      const calculationId = refreshed[0].calculation.id as string;
      assert.ok(refreshed.every(result => result.calculation.id === calculationId));
      assert.equal(await prisma.outings.count({ where: { group_id: groupId } }), 0);
      const quickRequest = {
        ...fixedRequest, smart_meetup_selection: selection(sessionId, calculationId, [placeId]),
      };
      await create(quickRequest, 404, "member");
      assert.equal(refreshed[0].intendedParticipantCount, 2);
      assert.equal(refreshed[0].includedParticipantCount, 2);
      assert.equal(refreshed[0].unavailableParticipantCount, 0);
      await call("GET", calculationPath, { sessionId: group.id, calculationId, status: 404 });
      await call("POST", refreshPath, { ...baseOptions, body: { recommendations: [] }, status: 400 });

      assert.equal(refreshed[0].status, "READY");
      assert.equal(refreshed[0].recommendations.length, 6);
      assert.equal(await prisma.meetup_recommendations.count({ where: {
        calculation_id: calculationId, total_duration_seconds: 200n,
      } }), 6);
      const ready = await call("GET", calculationPath, { ...baseOptions, calculationId });
      assert.equal(ready.status, "READY");
      assert.equal(ready.isPartial, false);
      assert.equal(ready.calculation.inputVersion, ready.inputVersion);
      assert.ok(ready.calculation.calculatedAt && ready.calculation.expiresAt);
      assert.deepEqual(ready.recommendations.map((r: { rank: number }) => r.rank), [1, 2, 3, 4, 5, 6]);
      assert.deepEqual(ready.recommendations.map((r: { placeId: string }) => r.placeId).sort(), placeIds.slice(0, 6));
      const recommendation = ready.recommendations.find((r: { placeId: string }) => r.placeId === placeId);
      assert.equal(recommendation.place.name, "Fixture venue 0");
      assert.equal(recommendation.averageRating, 4.5);
      assert.equal(recommendation.ratingCount, 2);
      assert.equal(recommendation.budgetLevel, "AFFORDABLE");
      assert.deepEqual(recommendation.explanationCodes, ["MATCHES_BUDGET"]);
      const independentEvent = {
        ...quickRequest, create_request_key: randomUUID(), group_id: null, occasion: "birthday",
        guest_phones: [phones[1]], guest_phones_whatsapp_opt_in: true,
      };
      await create({ ...independentEvent, scheduled_at: null }, 400);
      await create({ ...independentEvent, guest_phones_whatsapp_opt_in: false }, 400);
      const event = await create(independentEvent);
      assert.equal(event.status, "confirmed");
      assert.equal(event.type, "special_event");
      assert.equal(event.location_place_id, placeId);
      assert.equal(event.location_name, recommendation.place.name);
      assert.equal(event.location_latitude, location.latitude);
      assert.equal(event.location_longitude, location.longitude);
      assert.equal(event.location_address, null);
      assert.doesNotMatch(JSON.stringify(event), /smart_meetup_selection|input_fingerprint|30\.14682|31\.21846/);

      const origin = await prisma.saved_locations.create({ data: {
        user_id: member, ...privateOrigin, name: "Private starting point", location_type: "home",
      } });
      await prisma.default_starting_locations.create({ data: { user_id: member, saved_location_id: origin.id } });
      await prisma.user_location_privacy.update({ where: { user_id: member }, data: {
        automatic_routing_usage: true, consent_at: new Date(), consent_policy_version: locationUsagePolicyVersion,
      } });
      await call("PUT", sessionPath + "/preferences", { sessionId: group.id,
        body: { ...group.preferences, cityIds: ["EG-C"], budgetLevels: ["AFFORDABLE"] } });
      await approveRouting(group.id, "member", privateOrigin);
      const groupResult = await call("POST", refreshPath, { sessionId: group.id });
      assert.equal(groupResult.status, "PARTIAL");
      assert.equal(groupResult.sharedGeometry, null);
      assert.ok(groupResult.recommendations.length > 0);
      assert.ok(groupResult.recommendations.every((row: { routingMetrics?: unknown }) => !row.routingMetrics));
      assert.doesNotMatch(JSON.stringify(groupResult), /30\.14682|31\.21846/);
      const groupCalculation = groupResult.calculation.id as string;
      const groupFixedRequest = {
        ...fixedRequest, create_request_key: randomUUID(),
        smart_meetup_selection: selection(group.id, groupCalculation, [placeId]),
      };
      await create(groupFixedRequest, 403, "outsider");
      await create({ ...groupFixedRequest, group_id: null, occasion: "birthday" }, 403);
      const fixed = await create(groupFixedRequest, 201, "member");
      assert.equal(fixed.location_place_id, placeId);
      assert.equal(fixed.status, "confirmed");
      assert.equal(fixed.location_latitude, location.latitude);
      const order = [placeIds[1], placeIds[0]];
      const groupVoting = {
        ...outingRequest, create_request_key: randomUUID(),
        smart_meetup_selection: selection(group.id, groupCalculation, order),
        location_latitude: privateOrigin.latitude, location_longitude: privateOrigin.longitude,
        initial_vote_options: order.map(place_id => ({
          place_id, label: "Untrusted option", ...privateOrigin,
        })),
      };
      await create({ ...groupVoting, create_request_key: undefined }, 400);
      await create({ ...groupVoting, vote_deadline_hours: undefined }, 400);
      await create({ ...groupVoting, occasion: "birthday", location_name: "Venue" }, 400);
      await create({ ...groupVoting, smart_meetup_selection: selection(group.id, groupCalculation, [placeId, placeId]) }, 400);
      await create({ ...groupVoting, initial_vote_options: [groupVoting.initial_vote_options[0]] }, 400);
      const fabricated = placeIds[7];
      await create({
        ...groupVoting, smart_meetup_selection: selection(group.id, groupCalculation, [placeId, fabricated]),
        initial_vote_options: [groupVoting.initial_vote_options[1], { label: "Other venue", place_id: fabricated }],
      }, 400);
      const voting = await Promise.all([create(groupVoting), create(groupVoting)]);
      assert.equal(voting[0].id, voting[1].id);
      assert.equal(voting[0].status, "voting");
      assert.equal(voting[0].location_latitude, null);
      assert.equal(voting[0].location_longitude, null);
      const votePath = outingPath + "/{id}/vote-options";
      const options = await call("GET", votePath, { outingId: voting[0].id });
      assert.deepEqual(options.map((option: { place_id: string }) => option.place_id), order);
      assert.deepEqual(options.map((option: { latitude: number }) => option.latitude), [location.latitude, location.latitude]);
      assert.deepEqual(options.map((option: { label: string }) => option.label), ["Fixture venue 1", "Fixture venue 0"]);
      assert.equal(await prisma.outing_attendance.count({ where: { outing_id: voting[0].id, user_id: owner, status: "going" } }), 1);
      const five = await create({
        ...groupVoting, create_request_key: randomUUID(),
        smart_meetup_selection: selection(group.id, groupCalculation, placeIds.slice(0, 5)),
        initial_vote_options: placeIds.slice(0, 5).map(place_id => ({ label: "Venue", place_id })),
      });
      assert.equal((await call("GET", votePath, { outingId: five.id })).length, 5);
      assert.equal((await create({ ...fixedRequest, create_request_key: randomUUID() })).status, "confirmed");
      assert.doesNotMatch(JSON.stringify(ready.calculation), /fingerprint|digest|participant_id/i);
      for (const row of ready.recommendations) {
        assert.deepEqual(row.travelEstimates.map((estimate: { participant_id: string }) => estimate.participant_id), [owner]);
        assert.equal(row.estimateStatus, "REACHABLE");
        assert.equal(row.myTravelTimeSeconds, 100);
        assert.equal(row.myRoadDistanceMeters, 500);
        assert.equal(row.routingMetrics.participantCount, 2);
        assert.doesNotMatch(JSON.stringify(row.place), /source_id|source_type|participant|journey|duration|distance/i);
      }
      await assert.rejects(prisma.meetup_recommendations.create({ data: {
        calculation_id: calculationId, place_id: placeIds[7]!, rank: 11,
      } }));

      await prisma.places.update({ where: { id: placeId }, data: { publication_status: "archived" } });
      assert.equal((await create({ ...groupVoting, create_request_key: randomUUID() }, 409)).code, "stale_meetup_result");
      assert.equal((await create(groupVoting)).id, voting[0].id);
      await call("POST", refreshPath, { sessionId: group.id });
      assert.deepEqual(await call("GET", votePath, { outingId: voting[0].id }), options);
      await prisma.meetup_sessions.delete({ where: { id: group.id } });
      assert.equal((await create({ ...groupVoting, create_request_key: randomUUID() }, 404)).code, "stale_meetup_result");
      assert.equal((await call("GET", outingPath + "/{id}", { outingId: voting[0].id })).id, voting[0].id);
      const catalogStale = await call("GET", resultPath, baseOptions);
      assert.equal(catalogStale.status, "STALE");
      assert.deepEqual(catalogStale.recommendations, []);
      const next = await call("POST", refreshPath, baseOptions);
      assert.notEqual(next.calculation.id, calculationId);
      assert.ok(next.inputVersion > ready.inputVersion);
      assert.ok(next.recommendations.every((row: { placeId: string }) => row.placeId !== placeId));
      assert.equal(next.discovery.discoveredPlaceCount, 5);
      assert.equal(next.discovery.status, "EXHAUSTED");

      const replacementId = next.calculation.id as string;
      await fetch(base + sessionPath.replace("{sessionId}", sessionId) + "/participants/" + participantId, {
        method: "PATCH", headers: { authorization: "Bearer owner", "content-type": "application/json" },
        body: JSON.stringify({ transportation_mode: "WALKING" }),
      }).then(response => assert.equal(response.status, 200));
      const changed = await call("GET", calculationPath, { ...baseOptions, calculationId: replacementId });
      assert.equal(changed.status, "STALE");
      assert.ok(changed.inputVersion > changed.calculation.inputVersion);
      assert.deepEqual(changed.recommendations, []);
      assert.equal(changed.discovery.discoveredPlaceCount, 0);
      await call("PUT", sessionPath + "/preferences", {
        ...baseOptions, body: { ...configured.preferences, cityIds: ["EG-GZ"], governorateIds: [] },
      });
      const empty = await call("POST", refreshPath, baseOptions);
      const currentId = empty.calculation.id as string;
      assert.equal(empty.status, "NO_MATCHING_VENUES");
      assert.deepEqual(empty.recommendations, []);
      await prisma.meetup_calculations.update({ where: { id: currentId }, data: {
        expires_at: new Date(2),
      } });
      assert.equal((await call("GET", calculationPath, { ...baseOptions, calculationId: currentId })).status, "STALE");
      await call("DELETE", sessionPath, baseOptions);
      await call("POST", refreshPath, { ...baseOptions, status: 409 });
    });
  } finally {
    await prisma.meetup_sessions.deleteMany({ where: { created_by_user_id: { in: Object.values(users) } } });
    await prisma.outings.deleteMany({ where: { created_by: { in: Object.values(users) } } });
    await prisma.place_reviews.deleteMany({ where: { place_id: { in: placeIds } } });
    await prisma.places.deleteMany({ where: { id: { in: [...placeIds, gizaId, outsideId] } } });
    await prisma.governorates.deleteMany({ where: { administrative_code: inactiveCity, normalized_name: "test-" + inactiveCity.toLowerCase() } });
    await prisma.groups.deleteMany({ where: { id: groupId } });
    await prisma.users.deleteMany({ where: { id: { in: Object.values(users) } } });
    await deleteApp(firebase);
  }
});
