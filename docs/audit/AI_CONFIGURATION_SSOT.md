# AI configuration consolidation audit

Baseline: Git commit `d97fb38`, checked 10 December 2026. The audit covered the tracked tree and the checked-out agent, IDE, hook, MCP, workflow, skills and documentation locations, including ignored project configuration. Generated dependency trees, database dumps, observability output and historical backup copies were excluded from active configuration discovery. The checks for credentials report locations only.

## Configuration inventory and decisions

| Previous location | Finding and disposition |
| --- | --- |
| Local root `AGENTS.md`, `CLAUDE.md` and `.agents/AGENTS.md` | The two root files pointed to an ignored policy. A fresh clone had none of these files. The root now owns project policy and links to verified technical and product owners. The former private copy was archived locally and removed from rule discovery. |
| `.cursor/rules/global.mdc`, `.cursor/hooks.json`, `.agents/cursor-session.cjs` | The always-applied rule and session hook both loaded the same private policy. The generated rule now points at the root. The redundant session injection was removed locally and archived with the original hook configuration. Impeccable's post-write hook remains. |
| `.codex/config.toml`, `.cursor/mcp.json`, `backend/.cursor/settings.json` | Local MCP configurations and the Firebase plugin setting remain local. A Codex server command has a machine-specific absolute path. Tool availability now depends on the installed integration and applicable authorization. |
| `.codex/hooks.json`, Impeccable agent definitions and tooling | Codex's edit/stop checks and Cursor's UI hook/subagents remain local. The Windows-specific binary was tracked twice with the same Git blob. Both copies were removed from Git tracking. Existing installations keep their binary and associated files. |
| `.agents/skills/`, `.cursor/skills/`, `skills-lock.json` | Twenty-five upstream Flutter skills, the Impeccable installations and the external dependency lock were local. They remain opt-in local installations. Six project-specific workflows now have portable skill entries with generated Claude Code adapters. |
| `backend/.cursor/`, `backend/.specify/` | Ten Spec Kit skills use existing templates, local constitution, PowerShell scripts and workflow registry. They remain intact and local. The constitution and generated plans have no independent authority over root policy or approved scenarios. |
| `.github/` | Issue and PR templates were tracked. No active GitHub Actions workflow or Copilot entry existed in the baseline. A secret-free validation job and generated Copilot adapter now exist. |
| Other agent files and plans | No other tracked root/nested rule sets, MCP files, hooks or agent definitions were found in the baseline. Local setup notes, release receipts and historical implementation plans remain available for context. |

## Canonical locations and conflicts

- [AGENTS.md](../../AGENTS.md) owns the entry point and the authorization boundary. [Workflow](../ai/agent-workflow.md), [priority](../ai/instruction-priority.md) and [tool policy](../ai/tool-policy.md) own instructions about doing work.
- [Engineering](../engineering/README.md) routes to existing system, Flutter, backend, database, API, testing, security and release owners. It records reusable conventions from the former private policy. [Business](../business/README.md) routes to the existing scenarios, lifecycle, identity, permissions, catalog and offline owners.
- Current Flutter source uses manually wired feature-first layers, Provider, Dio, English/Arabic L10n, theme preferences, SQLite and MapLibre. Discover's local-first flow depends on installed public coverage and independently stored native cache resources. Background behavior depends on the native OS lifecycle. [Flutter architecture](../FLUTTER_ARCHITECTURE.md) · [Discover catalog](../development/DISCOVER_LOCAL_CATALOG.md)
- Current backend source uses Node 24, TypeScript, Express, Prisma and Neon PostgreSQL/PostGIS. The in-process jobs and authorized Socket.IO rooms operate with REST, Swagger/OpenAPI, Firebase identity and FCM, R2, structured logging, optional metrics and Valhalla routing. The deployed topology and mode availability require environment evidence. [Backend architecture](../BACKEND_ARCHITECTURE.md) · [Routing](../development/VALHALLA_ROUTING.md)
- The HTTP-only chat and URL-only image ADRs are superseded by Socket.IO with REST persistence and the R2 media pipeline. Explicit invitation decisions supersede automatic acceptance. Database V2 supersedes the old schema and rollout plans. Native map ambient caching replaced the Settings pack-download flow. Confirmed catalog behavior uses verified CDN snapshots and deltas with bounded API recovery. [ADRs](../ARCHITECTURE_DECISIONS.md) · [Catalog recovery](../development/DISCOVER_LOCAL_CATALOG.md)
- Historical Android background push guidance describes an older payload path. The current architecture directs readers to the native FCM source changes for the OS-rendered background and richer foreground behaviors. [Notifications](../NOTIFICATIONS.md#native-fcm-source-changes--2026-12-05)
- Existing product decisions and hosted verification limits remain with their owners. No requirements were revised. Disagreements between approved behavior and implementation must be resolved by the owner. [Instruction priority](../ai/instruction-priority.md)

## Version-controlled changes

| Change | Paths |
| --- | --- |
| Added canonical policy and references | `AGENTS.md`, `docs/ai/{README,agent-workflow,instruction-priority,tool-policy}.md`, `docs/{engineering,business}/README.md`, this report |
| Added agent entries | `CLAUDE.md`, `GEMINI.md`, `.cursor/rules/global.mdc`, `.github/copilot-instructions.md`, and six `.claude/skills/yalla-*/SKILL.md` files |
| Added portable skills | `.agents/.gitignore`, `.agents/skills/README.md`, and six `.agents/skills/yalla-*/SKILL.md` files |
| Added checks | `scripts/ai-config.mjs`, `.github/workflows/ai-config.yml` |
| Updated existing files | `.gitignore`, `package.json`, `docs/README.md`, Flutter and backend architecture references |
| Removed from tracking | `.agents/skills/impeccable/scripts/bin/windows-x64/impeccable.exe`, `.cursor/skills/impeccable/scripts/bin/windows-x64/impeccable.exe` |

The publishable policy, metadata and workflow files are allowlisted. Private dotenv files, MCP settings, tool histories and memory, machine-local providers, cached tools and debug output stay ignored. Tracked AI files and relevant local settings were checked for common literal credential forms and private key blocks. No confirmed credential value was found within that scope. Continue reviewing new staged settings and rotate any credential later found in Git. Historical files remain in Git history.

## Compatibility, validation and maintenance

See the [compatibility matrix and smoke checks](../ai/README.md) for official discovery references for Codex, Claude Code, Cursor, GitHub Copilot, Google Antigravity and Gemini CLI. This repo provides inspectable native entries and deterministic adapters. Client authentication, custom instruction settings, runtime skill invocation and entirely closed review/completion surfaces need verification in their respective clients.

From the repository root, run `npm run ai:sync` and `npm run ai:check`. The same check runs in GitHub Actions on push and pull request without installing project dependencies or reading service credentials. Edit the owner first when behavior or engineering standards change. Refresh adapters and review the staged diff. The validation scope covers maintained instruction files, linked paths and headings, generated configuration and a heuristic scan of Git-tracked settings. It cannot judge prose-level contradictions or certify all historical documents and secrets. [Maintenance instructions](../../AGENTS.md#maintain-this-configuration)

### Local evidence

- Node 24.11.0 ran the synchronization and validation commands. Four client adapters and six Claude skill entry points matched their generated contents.
- A fresh Git checkout of the staged tree passed. Isolated negative checks rejected a missing canonical file, broken document path and heading, an undeclared nested rule, invalid or stale generated frontmatter, a force-added private MCP config and a staged credential-shaped fixture. Synchronization restored the expected adapter and a second run left its contents unchanged. The fixture result omitted the test value.
- The staged diff was checked for whitespace errors and excluded application source, database definitions, migrations and release configuration. All 64 pre-existing working-tree paths matched their initial file hashes.
- Native agent sessions, legacy tool invocation and device flows were outside the local fixture checks.
