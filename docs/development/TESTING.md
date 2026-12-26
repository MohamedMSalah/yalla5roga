# Testing Yalla 5roga

Run checks against the checkout under review. Record the commit, local tool versions, targets and skipped checks with the result. A previous run records evidence for its own build and environment.

## Backend

From `backend/`, with Node.js and pnpm versions from `package.json`:

```sh
pnpm install --frozen-lockfile
pnpm typecheck
```

The repository excludes automated test suites and their output. CI still runs type checking, deployment and migration validation, and security scans. Use a disposable staging environment for manual API and device verification.

## Flutter

From `flutter/`:

```sh
flutter pub get
flutter analyze
```

## Device acceptance

Use a physical Android device for Android acceptance, a compatible staging API and disposable test users. Verify both English and Arabic, theme changes, narrow and large layouts, text scaling and reduced motion when the change affects UI. [Android setup](FLUTTER_ANDROID_SETUP.md)

- Sign in, restore the session on a cold start, and switch between two accounts. Verify profile, group and map state stay scoped to the current account.
- Exercise invite accept and decline, create an outing, cast or update a vote and record RSVP independently. Verify the confirmed venue and authorized foreground GPS arrival.
- Send and receive an outing chat message, reconnect and confirm exactly one stable message after replay. Check read-only behavior for closed chat and an account without access.
- Open an inbox item and an FCM notification from foreground and cold-start states. Confirm each tap opens the authorized context once.
- Pan Discover, inspect pins and a place's details and ratings, download a map pack and restart offline. Check the expected map region, cached catalog, offline chat feedback and restoration after reconnect.
- Start Group Smart Meetup, change consent or a starting point, continue or cancel a search, and verify stale selection recovery. Check caller-only transportation and unavailable routing states. [Search verification](SMART_MEETUP_SEARCH.md#swagger-verification)
- For upgrades, test a populated legacy catalog cache and a pending chat send. Check that refreshed catalog data and cursors reconcile while device-only pins and native offline packs remain accessible.

Keep production release decisions in the [deployment runbook](PRODUCTION_DEPLOYMENT.md) and [V2 cutover](../database-v2/application-impact-report.md).
