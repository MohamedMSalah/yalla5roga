# Controlled places release

The [compact release plan](PLACES_COMPACT_RELEASE.md) supersedes the client and staging counts below. The [API cutover and recovery guide](PLACES_API_CUTOVER.md) supersedes publication. Preserve legacy objects pending review.

**Decision on 16 December 2026 — hold.** The [pilot](../audit/PLACES_COVERAGE_REPORT.md) is a disposable rehearsal. It includes provisional selections, test URLs and 24 empty regions. Never upload its artifacts or reuse its approvals. The [operations guide](../development/PLACES_OPERATIONS.md) covers local-only execution.

## Release criteria

| Gate | Evidence and remaining work |
| --- | --- |
| Coverage and identity | All 27 governorates have leads. Only Cairo, Giza and Alexandria have visible pilot places. Require verified V2 areas, checks of current access and status, candidate conflict decisions, branch evidence and cross-source de-duplication. Recheck 376 old and three new held records without erasing history. |
| Provenance | [Sources](../audit/PLACES_SOURCE_INVENTORY.md) and [terms](../audit/PLACES_LICENSE_REPORT.md) must match the exact release. Obtain redistribution clearance for combined data or publish separated layers with appropriate terms. Verify upstream notices on API, offline surfaces and downloads. Keep disputed licenses and unverified media out. |
| Personal data | Run a restore rehearsal with representative test reviews, favorites, outing references and user permissions. Confirm ratings come only from authenticated first-party reviews. Block merges that could orphan a reference or double-count a review. Complete RLS, approved geography and cross-client integration checks. |
| Schema and migration | The contribution migration is local only. Review V2 diffs, role grants, backup, reversibility, validation queries and target identity before requesting migration approval. A moderator decision must lead to a validated catalogue change. No direct public write from a submitted report. |
| Capacity | The [quota review](../audit/PLACES_FREE_TIER_REPORT.md) requires actual account totals, forecast, transfer and usage headroom. Unknown readings block release. The local cache is a prototype. Prove freshness, suppression invalidation, resource isolation and rollback before serving application reads from it. |
| Mobile | [Storage](../audit/PLACES_STORAGE_REPORT.md) fails at scale. Require a more compact working layout or explicitly reduced supported offline scope. Rehearse interrupted, corrupt, insufficient-space, old-client and cross-region updates, offline deletion and platform scheduling. Device testing requires separate permission. |
| Performance | Check actual cold and concurrent viewport, name, radius and filtered search, then reproduce bounded Smart Meetup routing on the preserved Egyptian graph. Confirm participant consent, threshold expansion, per-mode suggestions and fairness. See [benchmarks](../audit/PLACES_BENCHMARK_REPORT.md). |
| Automation | A changed Overture release requires full validation. Require a separate review of monthly changes, signed-off source counts and quota evidence. No live schedule, production database, publisher, notifications or cleanup in development. |

## Rollout and recovery

Use the [API release and rollback procedure](PLACES_API_CUTOVER.md). Keep deployment restricted to the API and nearby-only app.
