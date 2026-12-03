# Documentation

Start with the [project README](../README.md) and [contribution guide](../CONTRIBUTING.md). Use the source and applied migration contract to verify technical behavior. The [product scenarios](PRODUCT_SCENARIOS.md) define approved requirements. The [user scenarios](USER_SCENARIOS.md) describe journeys and their verification status.

| Topic | Owning reference |
| --- | --- |
| System boundaries and runtime dependencies | [System architecture](SYSTEM_ARCHITECTURE.md) |
| Cross-layer transactions and sequences | [System design](SYSTEM_DESIGN.md) |
| Source and command layout | [Project structure](PROJECT_STRUCTURE.md) |
| Engineering and product decisions | [Architecture decisions](ARCHITECTURE_DECISIONS.md) and [business rules](BUSINESS_LOGIC.md) |
| Platform and API internals | [Flutter](FLUTTER_ARCHITECTURE.md), [backend](BACKEND_ARCHITECTURE.md), and [API contracts](API_CONTRACTS.md) |
| Identity and delivery | [Authentication and authorization](AUTHENTICATION_AND_AUTHORIZATION.md) and [notifications](NOTIFICATIONS.md) |
| Data and catalogue operations | [Database architecture](DATABASE_ARCHITECTURE.md), [ERD](database-v2/ERD.md), [place catalog](development/PLACE_CATALOG.md), and [nationwide synchronization evidence](audit/NATIONWIDE_PLACE_SYNC_VERIFICATION.md) |
| Smart Meetup and routing operations | [Smart Meetup search](development/SMART_MEETUP_SEARCH.md) and [Valhalla](development/VALHALLA_ROUTING.md) |
| Development and production | [Local setup](development/RUN_LOCAL_AND_PRODUCTION.md), [environment variables](development/ENVIRONMENT_CONFIGURATION.md), [service setup](SERVICE_SETUP_GUIDE.md), [testing](development/TESTING.md), [observability](development/OBSERVABILITY.md), and [deployment](development/PRODUCTION_DEPLOYMENT.md) |

The [V2 cutover report](database-v2/application-impact-report.md) records compatibility and release gates. The [evidence index](audit/README.md) points to historical verification. [System design history](system-design/README.md) and the [pre-V2 geography plan](geographical-restructuring/00_MASTER_INDEX.md) provide design history.
