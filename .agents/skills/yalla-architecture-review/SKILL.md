---
name: yalla-architecture-review
description: Review Yalla 5roga architecture, module ownership, ADRs, cross-layer boundaries, and documentation.
---

1. Locate boundaries in the [repository map](../../../docs/PROJECT_STRUCTURE.md). Trace normal and failure paths from the entry point to authoritative persistence.
2. Identify existing contract owners, lifecycle boundaries and reuse opportunities. Check [ADRs](../../../docs/ARCHITECTURE_DECISIONS.md) and [approved product rules](../../../docs/business/README.md).
3. Review coupling, rollout and failure recovery. Cite relevant implementation and tests when identifying discrepancies. Update affected owning docs and diagrams and record a new ADR for an architectural decision.
