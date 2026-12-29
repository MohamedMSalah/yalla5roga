# Contributing to Yalla 5roga

Set up your workspace using the [local run guide](docs/development/RUN_LOCAL_AND_PRODUCTION.md).

1. Start from an up-to-date integration branch agreed for the change. Use a focused topic branch and check `git status` before editing shared worktrees.
2. Keep the pull request scoped to one change. Review staged paths, including generated files, before committing. Use descriptive commits and preserve existing work.
3. Update the owning documentation when an interface, schema, workflow or operating step changes. Include the evidence behind release or compatibility claims.
4. Test the affected layers using isolated targets. In the pull request, list the commands and results, migration or rollout implications, and checks still pending. [Testing guide](docs/development/TESTING.md)
5. Request review before merging. Schema and release changes follow the [deployment runbook](docs/development/PRODUCTION_DEPLOYMENT.md).
6. Any new Flutter feature requiring a map **MUST** use the centralized `AppMap` widget (`flutter/lib/core/widgets/app_map.dart`) with `MapConfig`, `MapLayout`, and `MapFeatures`. See [AGENTS.md](AGENTS.md).
7. Voice note architecture, upload/confirmation limits, caching, and playback rules live in [docs/VOICE_NOTES.md](docs/VOICE_NOTES.md).

Open a feature request for a material behavior change. Report security issues privately through the route described in [SECURITY.md](SECURITY.md).
