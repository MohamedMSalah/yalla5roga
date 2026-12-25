import assert from "node:assert/strict";
import test from "node:test";
import { SavedLocationDataSource } from "../src/datasources/users/saved-location.datasource.js";
import { CurrentUserLocationPreferencesUseCase } from "../src/usecases/users/location-privacy.usecases.js";
import type { EffectiveStartingLocation } from "../src/types/users/saved-location.types.js";

function makePreferencesUseCase(params: {
  storedOnboardingCompleted: boolean;
  defaultLocation: EffectiveStartingLocation | null;
}) {
  const now = new Date("2026-12-25T10:00:00.000Z");
  const fakePrivacyRepo = {
    transaction: async <T>(run: (tx: unknown) => Promise<T>) => run({}),
    lockUsers: async () => [
      {
        id: "user-1",
        created_at: now,
        updated_at: now,
        default_transport_mode: "CAR" as const,
        location_onboarding_completed: params.storedOnboardingCompleted,
      },
    ],
    get: async () => null,
  };
  const fakeSavedRepo = {
    getDefault: async () => params.defaultLocation,
    listWithDefault: async () => ({
      locations: params.defaultLocation ? [params.defaultLocation] : [],
      defaultLocation: params.defaultLocation,
    }),
  };
  const useCase = new CurrentUserLocationPreferencesUseCase(
    fakeSavedRepo as never,
    async () => [],
  );
  Object.assign(useCase, { repository: fakePrivacyRepo });
  return useCase;
}

const validDefault: EffectiveStartingLocation = {
  source: "saved_location",
  reference_id: "37dd17a6-9a69-4c4e-9201-57aad85da9fb",
  name: "Home",
  latitude: 30.0444,
  longitude: 31.2357,
  approximate_area: "Cairo",
  location_type: "home",
  place_id: null,
  preferred_transportation_mode: null,
  privacy_mode: "approximate",
  is_default: true,
};

test("locationOnboardingCompleted is derived from a valid saved default location", async () => {
  const withLocationButStaleColumn = makePreferencesUseCase({
    storedOnboardingCompleted: false,
    defaultLocation: validDefault,
  });
  const withoutLocationButStaleColumn = makePreferencesUseCase({
    storedOnboardingCompleted: true,
    defaultLocation: null,
  });

  const populated = await withLocationButStaleColumn.execute("user-1", true);
  const empty = await withoutLocationButStaleColumn.execute("user-1", true);

  assert.equal(populated.locationOnboardingCompleted, true);
  assert.equal(empty.locationOnboardingCompleted, false);
});

test("SavedLocationDataSource.delete resets location_onboarding_completed only when removing the last location", async () => {
  const makeFixture = (hasRemaining: boolean) => {
    const userUpdates: unknown[] = [];
    const tx = {
      $queryRaw: async () => [{ id: "user-1" }],
      default_starting_locations: {
        findUnique: async () => ({ saved_location_id: "loc-1" }),
        upsert: async () => ({ user_id: "user-1" }),
      },
      saved_locations: {
        findFirst: async () => (hasRemaining ? { id: "loc-2" } : null),
        deleteMany: async () => ({ count: 1 }),
      },
      users: {
        updateMany: async (args: unknown) => {
          userUpdates.push(args);
          return { count: 1 };
        },
      },
    };
    const source = new SavedLocationDataSource({
      $transaction: async <T>(run: (client: unknown) => Promise<T>) => run(tx),
    } as never);
    // Avoid executing real PostgreSQL set_config inside unit test.
    source.transaction = async <T>(_userId: string, run: (client: unknown) => Promise<T>) =>
      run(tx as never);
    return { source, userUpdates };
  };

  const lastDelete = makeFixture(false);
  const lastResult = await lastDelete.source.delete("user-1", "loc-1");
  assert.equal(lastResult.count, 1);
  assert.equal(lastDelete.userUpdates.length, 1);
  assert.deepEqual(
    (lastDelete.userUpdates[0] as { data: { location_onboarding_completed: boolean } }).data
      .location_onboarding_completed,
    false,
  );

  const nonLastDelete = makeFixture(true);
  const nonLastResult = await nonLastDelete.source.delete("user-1", "loc-1");
  assert.equal(nonLastResult.count, 1);
  assert.equal(nonLastDelete.userUpdates.length, 0);
});
