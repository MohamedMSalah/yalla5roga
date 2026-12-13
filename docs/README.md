# Yalla 5roga documentation

Use the [project overview](../README.md) for a tour and the [local development guide](development/RUN_LOCAL_AND_PRODUCTION.md) to set up an isolated workspace. The [product overview](PROJECT_OVERVIEW.md) explains the project scope. [Product scenarios](PRODUCT_SCENARIOS.md) define the requirements. [User scenarios](USER_SCENARIOS.md) describe the journeys and their verification status.

## Architecture

| Reference | Covers |
| --- | --- |
| [System architecture](SYSTEM_ARCHITECTURE.md) | Runtime boundaries, service dependencies, deployment topology |
| [System design](SYSTEM_DESIGN.md) | Cross-layer flows, transactions, and interaction diagrams |
| [Flutter](FLUTTER_ARCHITECTURE.md) · [Backend](BACKEND_ARCHITECTURE.md) | Client layers, startup, caching, API request flow, and realtime delivery |
| [Architectural decisions](ARCHITECTURE_DECISIONS.md) · [Repository structure](PROJECT_STRUCTURE.md) | Decision records and source navigation |

## Product features

| Reference | Covers |
| --- | --- |
| [Account setup](USER_SCENARIOS.md#142-account-and-authentication) · [Account security](AUTHENTICATION_AND_AUTHORIZATION.md) | Sign-in, sign-up, first starting location, recovery, and account deletion |
| [Groups](USER_SCENARIOS.md#144-invitation-and-membership) · [Outings](USER_SCENARIOS.md#143-outing-creation) | Membership, invitations, drafts, and events |
| [Voting](USER_SCENARIOS.md#145-place-voting) · [Attendance](USER_SCENARIOS.md#146-attendance) · [Business rules](BUSINESS_LOGIC.md) | Ballots, deadlines, confirmation, RSVP, and GPS arrival |
| [Outing chat](USER_SCENARIOS.md#148-outing-chat) · [Notifications](NOTIFICATIONS.md) | Permissions, realtime updates, offline sends, inbox, and push |
| [Smart Meetup](development/SMART_MEETUP_SEARCH.md) · [Valhalla](development/VALHALLA_ROUTING.md) | Reachability, ranking, mode coverage, and routing operations |
| [Discover](USER_SCENARIOS.md#1410-discover-and-suggestions) · [Offline catalog](development/DISCOVER_LOCAL_CATALOG.md) · [Catalog operations](development/PLACE_CATALOG.md) | Branch discovery, local queries, downloads, sync, and source rights |
| [Place details](development/PLACE_DETAILS_IMPLEMENTATION.md) | Views, branch details, media, and reviews |

## Data, interfaces and security

- [Database V2](DATABASE_ARCHITECTURE.md) links to the schema, migrations, indexing, ERD, data dictionary and application cutover.
- [API conventions](API_CONTRACTS.md) cover REST and Socket.IO. [OpenAPI assembly](../backend/src/config/swagger.ts) points to the route and schema definitions used for the served contract.
- [Authentication and authorization](AUTHENTICATION_AND_AUTHORIZATION.md) covers sessions, ownership, and location privacy. See the [security policy](../SECURITY.md) for private reporting.

## Development, testing and deployment

- [Project instructions](../AGENTS.md) and [AI agent setup](ai/README.md) cover the engineering workflow and configuration validation.

- [Local workflow](development/RUN_LOCAL_AND_PRODUCTION.md), [environment reference](development/ENVIRONMENT_CONFIGURATION.md), [service setup](SERVICE_SETUP_GUIDE.md), and [Android setup](development/FLUTTER_ANDROID_SETUP.md).
- [Testing](development/TESTING.md), [observability and local performance checks](development/OBSERVABILITY.md), and the [contribution workflow](../CONTRIBUTING.md).
- [Deployment and release gates](development/PRODUCTION_DEPLOYMENT.md) and [Database V2 cutover](database-v2/application-impact-report.md).

## Verification and design history

Read the [verification index](audit/README.md) for dated results, including catalog performance, device acceptance and release evidence. The [system design history](system-design/README.md) and the [earlier geography plan](geographical-restructuring/00_MASTER_INDEX.md) record decisions from their respective revisions.
