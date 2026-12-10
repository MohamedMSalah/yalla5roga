import assert from "node:assert/strict";
import { test } from "node:test";
import { LocationPrivacyPolicy } from "../src/services/users/location-privacy-policy.js";
import { publishCurrentUserLocationChange, reconcileDataChanges } from "../src/realtime/data-changes.js";

const policy = new LocationPrivacyPolicy();
const point = { latitude: 30.039175, longitude: 31.201979 };

test("group visibility inherits global visibility and cannot loosen a saved-location restriction", () => {
  assert.equal(policy.effectiveVisibility("HIDDEN", "approximate", "authorized_exact"), "APPROXIMATE");
  assert.equal(policy.effectiveVisibility("EXACT", null, "approximate"), "APPROXIMATE");
  assert.equal(policy.effectiveVisibility("APPROXIMATE", "exact", "private"), "HIDDEN");
  assert.equal(policy.effectiveVisibility("EXACT", null, "authorized_exact"), "EXACT");
});

test("participant points are emitted only at their allowed precision", () => {
  assert.equal(policy.visiblePoint("HIDDEN", point), null);
  assert.deepEqual(policy.visiblePoint("EXACT", point), { ...point, accuracy_meters: null });
  const coarse = policy.visiblePoint("APPROXIMATE", point);
  assert.ok(coarse && coarse.accuracy_meters === 4000);
  assert.notEqual(coarse.latitude, point.latitude);
  assert.notEqual(coarse.longitude, point.longitude);
  assert.deepEqual(policy.visiblePoint("APPROXIMATE", {
    latitude: point.latitude + 0.001, longitude: point.longitude + 0.001,
  }), coarse);
});

test("location invalidation replay contains metadata only and is scoped to the account", () => {
  const baseline = reconcileDataChanges("fixture-owner", null).cursor;
  publishCurrentUserLocationChange("fixture-owner");
  const own = reconcileDataChanges("fixture-owner", baseline);
  assert.deepEqual(own.changes, [{ kind: "personal_locations", cursor: own.cursor }]);
  assert.deepEqual(reconcileDataChanges("fixture-other", baseline).changes, []);
});
