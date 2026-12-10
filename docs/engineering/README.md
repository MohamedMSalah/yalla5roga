# Engineering standards

| Area | Owning reference |
| --- | --- |
| Architecture and repository structure | [System architecture](../SYSTEM_ARCHITECTURE.md), [ADRs](../ARCHITECTURE_DECISIONS.md), [project structure](../PROJECT_STRUCTURE.md) |
| Flutter and UI | [Flutter architecture](../FLUTTER_ARCHITECTURE.md), [design system](../../DESIGN.md) |
| Backend and API | [Backend architecture](../BACKEND_ARCHITECTURE.md), [API contracts](../API_CONTRACTS.md), [OpenAPI assembly](../../backend/src/config/swagger.ts) |
| Database | [Database V2](../DATABASE_ARCHITECTURE.md), [Prisma schema](../../backend/prisma/schema.prisma), [immutable migration chain](../../backend/prisma/migrations/) |
| Security | [Security policy](../../SECURITY.md), [authentication and authorization](../AUTHENTICATION_AND_AUTHORIZATION.md), [deletion policies](../database-v2/deletion-policies.md) |
| Performance and resilience | [Observability and measurement](../development/OBSERVABILITY.md), [Discover storage and synchronization](../development/DISCOVER_LOCAL_CATALOG.md), [Meetup search budgets](../development/SMART_MEETUP_SEARCH.md) |
| Testing and release | [Testing](../development/TESTING.md), [environment setup](../development/ENVIRONMENT_CONFIGURATION.md), [deployment and migration gates](../development/PRODUCTION_DEPLOYMENT.md), [contributing](../../CONTRIBUTING.md) |

## Code and boundary conventions

- Use the existing layer and owner. Keep Flutter SDK and network calls behind adapters, with presentation and data depending on domain interfaces. Register app-scoped providers through startup composition and the app, and dispose route-scoped work on exit. Reuse shared theme, layout, semantics and English/Arabic L10n. Verify both directions, text scaling, focus, reduced motion and effective 48dp tap targets within the design system's component rules.
- Keep backend routing, authentication, validation, use cases and persistence distinct. Reuse the route's validation, typed errors and response shape. Update OpenAPI and consumers together. Scope authorization to the current resource and actor, including realtime rooms. Inspect existing transactions, locks and deduplication before modifying concurrent workflows.
- Keep SQL parameterized and applied migration bytes immutable. Rehearse forward migrations with PostGIS, check the expected database identity and migration history, and verify restore readiness before approved deployment. Use disposable databases for resets and schema pushes.
- Preserve account and API-origin cache boundaries, stale-response guards and bounded retries and reconciliation. Measure hot paths with representative geography and account workloads. Keep public catalog data, private location state and MapLibre caches under their existing lifecycles.
