# Agent development workflow

1. Read the root [project instructions](../../AGENTS.md) and the applicable engineering, product and scoped references.
2. Check Git status and read existing implementations, callers, tests and interfaces. Identify pre-existing changes and their ownership.
3. Identify affected modules, dependencies, persisted state, side effects and integration boundaries.
4. Check the requested behavior against the [business rules](../business/README.md). Surface unresolved conflicts with the owner.
5. Evaluate architecture, permissions, private data, lifecycle, failure recovery and performance for the affected paths.
6. Reuse existing components, services, authorization checks, adapters and tests.
7. Implement the smallest complete solution. Keep unrelated edits out, validate inputs at boundaries and keep credentials in approved configuration.
8. Run relevant formatting, analysis, contract and regression checks from the [testing guide](../development/TESTING.md). Use isolated targets and verify release or device paths separately when relevant.
9. Verify backward compatibility with existing callers and persisted data. Check retries, concurrent changes and partial failures where relevant.
10. Update owning architecture, product, API, security and release documentation and affected diagrams in the same change.
11. Review the final diff. Report commands, results, evidence, gaps and remaining risks. Review the staged paths separately before any authorized commit.

Follow the authorization rules in [AGENTS.md](../../AGENTS.md) and the [release runbook](../development/PRODUCTION_DEPLOYMENT.md) before operations against shared services.
