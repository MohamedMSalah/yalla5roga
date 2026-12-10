# Yalla 5roga project instructions

This is the canonical project entry point. Before planning, editing, reviewing or testing, read the [development workflow](docs/ai/agent-workflow.md), [instruction priority](docs/ai/instruction-priority.md) and the applicable references below. Open linked files from the repository root when your agent does not load them automatically.

| For work on | Read |
| --- | --- |
| Architecture and source navigation | [System architecture](docs/SYSTEM_ARCHITECTURE.md), [repository structure](docs/PROJECT_STRUCTURE.md), [architecture decisions](docs/ARCHITECTURE_DECISIONS.md) |
| Coding and verification | [Engineering standards](docs/engineering/README.md) |
| Product behavior and cross-layer invariants | [Business rules index](docs/business/README.md) |
| Tools, skills, integrations and environment access | [Tool policy](docs/ai/tool-policy.md), [project skills](.agents/skills/README.md) |
| Agent discovery and validation | [Agent setup](docs/ai/README.md) |

## Required boundaries

- Preserve user edits, published contracts and application behavior outside the authorized scope. Find the existing owner before adding functionality or dependencies.
- Protect credentials, private account and location data, and signing material. Keep validation and access controls in place.
- Require explicit applicable authorization to commit, push, deploy, modify production resources or perform destructive database operations. Confirm the target and use the approved project procedure.
- Report verification you actually ran, its outcome and any remaining gaps. Production readiness requires evidence from the affected environment.

## Maintain this configuration

When an architecture decision, business rule, standard or security requirement changes, update its owning document and any affected links in this entry point. Update shared skills only when their procedures change. Run `npm run ai:sync` to refresh the generated adapters, then `npm run ai:check` and review the diff. Keep shared rules in their owning files.
