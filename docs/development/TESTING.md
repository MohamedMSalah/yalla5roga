# Testing Yalla 5roga

Run checks against the checkout under review. Record the commit, local tool versions, targets and skipped checks with the result. A previous run records evidence for its own build and environment.

## Backend

From `backend/`, with Node.js and pnpm versions from `package.json`:

```sh
pnpm install --frozen-lockfile
pnpm typecheck
pnpm test
pnpm test:contract
```

The test scripts preload `tests/support/isolated-database.ts`, which removes ambient database and provider credentials. Without an isolated test database, the harness points at an unreachable loopback address and some integration scenarios skip. For V2 database integration, prepare a disposable loopback PostgreSQL/PostGIS database named `yalla_test*`, apply the migrations, then load `database/03_seed_reference_data.sql`. Set `YALLA_TEST_DATABASE_URL` before executing tests. Fixture suites may mutate that database. Use the dedicated `yalla_test_v2_catalog` database for the catalog/curator suite. [V2 acceptance report](../database-v2/application-impact-report.md)

When running several database suites against one disposable catalog database, serialize test files because the suites set up shared geography and eligibility-policy fixtures. Concurrency tests still run several operations inside the same test case. Start a repeat run from a freshly migrated and reference-seeded database when validating the catalog/curator suite. During release verification, the reused fixture withheld the import with `unverified_geography`, and the same case passed against a fresh fixture.

```sh
pnpm exec tsx --test --test-concurrency=1 --import ./tests/support/isolated-database.ts tests/*.test.ts
```

Run the reviewed-geography fixture separately against a migrated and reference-seeded `yalla_test_geography` database with no Alexandria governorate. Set `YALLA_RUN_GEOGRAPHY_DATABASE_TEST=1` and run `tests/reviewed-geography.test.ts` with the same preload. Set `YALLA_TEST_VALHALLA_URL` to an available private sidecar to exercise the two live routing tests. [Routing runbook](VALHALLA_ROUTING.md) · [Discover backend QA](../audit/DISCOVER_LOCAL_CATALOG_BACKEND_QA.md)

### Flutter requests against the V2 API

From `backend`, point `YALLA_TEST_DATABASE_URL` at a freshly migrated and seeded disposable `yalla_test_flutter_smoke` database on loopback. Set `RUN_FLUTTER_V2_SMOKE=1` and run the combined Node and Flutter fixture:

```sh
pnpm exec tsx --test --import ./tests/support/isolated-database.ts tests/flutter-social-v2-smoke.test.ts
```

The test starts Express on loopback, uses synthetic Firebase verification and loads the group, outing roster and inbox through Flutter's normal Dio adapters. It verifies the committed ballot, RSVP, chat message and read receipt in PostgreSQL and cleans up the scenario. [Client verification](../audit/FLUTTER_DATABASE_V2_VERIFICATION.md)

Compare HTTP behavior with the served Swagger and Express route registration. Exercise both authorized and denied operations when checking a protected route. The [deployment runbook](PRODUCTION_DEPLOYMENT.md) covers staging acceptance with disposable identities, private Valhalla and provider integrations. The [observability guide](OBSERVABILITY.md) covers the local load harness.

## Flutter

From `flutter/`:

```sh
flutter pub get
flutter analyze
flutter test
```

Pass an existing test path to `flutter test` for a focused run. For example, `test/meetup_discovery_map_test.dart` covers search/map presentation, `test/viewport_storage_test.dart` covers viewport cache behavior, and `test/chat_send_queue_test.dart` covers queued chat sends. Headless tests use substitutes for plugins and cannot exercise native maps, real FCM, or device GPS.

## Device acceptance

Use a physical Android device for Android acceptance, a compatible staging API and disposable test users. On the Windows development laptop use the Galaxy A56 over USB or wireless ADB. For a device-bound test pass its exact ID, for example `flutter test integration_test -d DEVICE_ID`, only after verifying the Flutter and ADB inventories. Skip Android runtime tests when the phone is unavailable. Verify both English and Arabic, theme changes, narrow and large layouts, text scaling and reduced motion when the change affects UI. [Android setup](FLUTTER_ANDROID_SETUP.md)

- Sign in, restore the session on a cold start, and switch between two accounts. Verify profile, group and map state stay scoped to the current account.
- Exercise invite accept and decline, create an outing, cast or update a vote and record RSVP independently. Verify the confirmed venue and authorized foreground GPS arrival.
- Send and receive an outing chat message, reconnect and confirm exactly one stable message after replay. Check read-only behavior for closed chat and an account without access.
- Open an inbox item and an FCM notification from foreground and cold-start states. Confirm each tap opens the authorized context once.
- Pan Discover, inspect pins and a place's details and ratings, download a map pack and restart offline. Check the expected map region, cached catalog, offline chat feedback and restoration after reconnect.
- Start Group and Quick Meetup, change consent or a starting input, continue or cancel a search and verify stale selection recovery. Check caller-only route details and unsupported mode or unavailable routing feedback. Apply the [Flutter search handoff](SMART_MEETUP_SEARCH.md#flutter-handoff) acceptance criteria when the compatibility work lands.
- For upgrades, test a populated legacy catalog cache and a pending chat send. Check that refreshed catalog data and cursors reconcile while device-only pins and native offline packs remain accessible.

Keep production release decisions in the [deployment runbook](PRODUCTION_DEPLOYMENT.md) and [V2 cutover](../database-v2/application-impact-report.md).
