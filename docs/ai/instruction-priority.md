# Instruction priority

Project precedence, highest first:

1. Platform-level and mandatory safety instructions.
2. Explicit authorized user instructions for the task.
3. Root [AGENTS.md](../../AGENTS.md).
4. Applicable canonical engineering, security and business documents linked by the root.
5. Scoped module instructions, when present.
6. Agent-specific preferences, skills, hooks and tool settings.

Scoped instructions can refine a general convention within their module. They must preserve access controls, security requirements and business invariants. Tool approval, environment access and source-control permissions remain governed by the platform and the applicable user authorization.

Check current source, contracts and migrations for what the system actually does. The [product scenarios](../PRODUCT_SCENARIOS.md) own approved product requirements. Read ADR statuses before applying old decisions. Dated implementation plans, rollout receipts and audit notes are evidence for their revisions. If implementation and approved behavior disagree, describe both, protect current behavior and raise the unresolved decision with the owner.

A client may load user, project and nested instructions in a different order. Apply this hierarchy when interpreting the loaded text. Declare any new committed scoped instruction in the [agent setup](README.md) and validation script so a second project-wide rule set cannot appear silently.
