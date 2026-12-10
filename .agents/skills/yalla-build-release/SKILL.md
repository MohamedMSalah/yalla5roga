---
name: yalla-build-release
description: Prepare Yalla 5roga Flutter or backend artifacts, rehearse migrations, and verify an explicitly authorized release.
---

1. Read the [environment](../../../docs/development/ENVIRONMENT_CONFIGURATION.md), [testing](../../../docs/development/TESTING.md) and [release](../../../docs/development/PRODUCTION_DEPLOYMENT.md) guides. Verify the source revision and intended environment.
2. Build with pinned tools and inspect the release tree for secrets, exports and debugging material.
3. For approved migrations, verify the recovery point, rehearse the exact pending SQL and check history, checksums and database invariants afterward.
4. Verify smoke and acceptance gates in the affected environments and report open blockers.
