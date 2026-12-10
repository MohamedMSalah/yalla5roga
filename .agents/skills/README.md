# Shared Yalla 5roga skills

The [project instructions](../../AGENTS.md) govern each skill. Read the applicable skill directly if your client does not index it.

| Skill | Use |
| --- | --- |
| [Architecture review](yalla-architecture-review/SKILL.md) | Review module ownership and decisions, maintain documentation and diagrams |
| [Backend and API](yalla-backend-api/SKILL.md) | Implement or review backend features, contracts and API performance |
| [Flutter and offline](yalla-flutter-offline/SKILL.md) | Implement UI and offline flows, debug synchronization issues |
| [Database and performance](yalla-database-performance/SKILL.md) | Review SQL, Prisma, PostGIS, migrations and query plans |
| [Verification and security](yalla-verification-review/SKILL.md) | Test, debug, review access control and inspect regression evidence |
| [Build and release](yalla-build-release/SKILL.md) | Build artifacts, rehearse migrations and check approved release gates |

Put each project skill in `yalla-*/SKILL.md`. The sync command generates Claude Code entries in its native skill directory. Existing upstream Flutter, Impeccable and Spec Kit installations stay local. See [agent setup](../../docs/ai/README.md) for discovery and setup.
