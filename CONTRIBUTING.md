# Contributing to Yalla 5roga

Follow [AGENTS.md](AGENTS.md) for repository rules. Set up your workspace using the [local run guide](docs/development/RUN_LOCAL_AND_PRODUCTION.md).

1. Start from an up-to-date integration branch agreed for the change. Use a focused topic branch and check `git status` before editing shared worktrees.
2. Keep the pull request scoped to one change. Review staged paths, including generated files, before committing. Use descriptive commits and preserve existing work.
3. Update the owning documentation when an interface, schema, workflow or operating step changes. Include the evidence behind release or compatibility claims.
4. Test the affected layers using isolated targets. In the pull request, list the commands and results, migration or rollout implications, and checks still pending. [Testing guide](docs/development/TESTING.md)
5. Request review before merging. Schema and release changes follow the [deployment runbook](docs/development/PRODUCTION_DEPLOYMENT.md).

Open a feature request for a material behavior change. Report security issues privately through the route described in [SECURITY.md](SECURITY.md).

## Editor integrations

Open the monorepo root so tool paths resolve. Codex options and hooks live in `.codex/`. Cursor loads root guidance through `.cursor/rules/global.mdc` and maintains its own hook, MCP and skill files. Connection and hook availability depend on the local tool installation. Keep tool-specific configuration in its respective directory and put repository-wide rules in [AGENTS.md](AGENTS.md).
