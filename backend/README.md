# yalla-5roga-backend

The backend uses Database V2. The startup check requires the V2 baseline and its forward migrations. [Database architecture](../docs/DATABASE_ARCHITECTURE.md) · [Application cutover](../docs/database-v2/application-impact-report.md)

Install with `pnpm install --frozen-lockfile` on Node.js 24. Run `pnpm build` to generate Prisma Client and compile the backend. For authenticated integration checks, apply the migrations and reference seed to disposable PostgreSQL/PostGIS, point `YALLA_TEST_DATABASE_URL` at a loopback database named `yalla_test*`, then run `pnpm test`. The fixture bootstrap clears hosted-provider configuration. [Environment reference](../docs/development/ENVIRONMENT_CONFIGURATION.md) · [Deployment runbook](../docs/development/PRODUCTION_DEPLOYMENT.md)

For local API startup, start with the [onboarding guide](../docs/development/RUN_LOCAL_AND_PRODUCTION.md). The [test guide](../docs/development/TESTING.md) covers isolated database fixtures, live routing fixtures and release checks. [API reference](../docs/API_CONTRACTS.md)

### Smart Meetup

Smart Meetup ranks catalog branches by geographic distance and fairness. Opening a recommended place loads the caller’s transportation options. [Search workflow and OpenAPI verification](../docs/development/SMART_MEETUP_SEARCH.md)
