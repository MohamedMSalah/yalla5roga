---
name: yalla-database-performance
description: Review Yalla 5roga Prisma, Neon PostgreSQL, PostGIS, data ownership, migrations, query plans, and performance.
---

1. Trace persistence using [Database V2](../../../docs/DATABASE_ARCHITECTURE.md), Prisma, applied SQL and runtime grants. Identify affected rows, constraints and permissions.
2. Inspect queries and round trips before changing indexes or batching. Compare representative plans on an isolated target. Use read-only plans on approved shared targets and avoid private data in diagnostics.
3. Follow the [release runbook](../../../docs/development/PRODUCTION_DEPLOYMENT.md) for verified targets, backup recovery and exact migration rehearsal. Check privileges and PostgreSQL-only objects alongside the Prisma schema.
