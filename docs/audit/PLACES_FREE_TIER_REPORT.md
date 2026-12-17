# Free tier and database cost review

Verified published plan descriptions on 16 December 2026. Account-level consumption, plan assignments and billing periods remain unverified. No subscription, paid resource, scheduled task or public distribution was activated.

| Metric | Published free allowance used for the check | Evidence |
| --- | ---: | --- |
| PostgreSQL project storage | 1 GB | [Neon pricing](https://neon.com/pricing) |
| Project compute per month | 100 CU-hours | [Neon pricing](https://neon.com/pricing) |
| Project public transfer per month | 5 GB | [Neon plans](https://neon.com/docs/introduction/plans) and [pricing](https://neon.com/pricing) |
| R2 Standard storage | 10 GB-month | [Cloudflare R2 pricing](https://developers.cloudflare.com/r2/pricing/) |
| Class A / Class B per month | 1 million / 10 million | [R2 pricing](https://developers.cloudflare.com/r2/pricing/) |
| Worker requests per day, if used | 100,000 | [Workers limits](https://developers.cloudflare.com/workers/platform/limits/) |

Use actual totals for the whole relevant project or account. Free allocations can be consumed by unrelated workloads. Count cache misses, conditional writes, HEAD checks, lifecycle and audit requests. Direct advertised R2 egress pricing does not cover origin database transfer or unrelated products. There is no new Worker.

## Staging evidence

The previous read-only hosted aggregate was 101,113,856 bytes. It is historical. The local restored pilot with private staging schema was 143,881,919 bytes before selection. Public user tables occupied 88,375,296 bytes including 9,871,360 of indexes. The largest relations were import candidates (57,786,368), place sources (12,484,608), places (4,571,136), and catalogue changes (2,097,152). The pilot holds no representative live transactional population. PostgreSQL installation and extension overhead is included in database size. The four named relations include their indexes.

**Capacity is not certified.** Linear extrapolation of places and source rows only at the observed density gives about 637 MB at 300,000. Extrapolating the four relations together gives about 2.88 GB. Neither is a measurement at scale. Candidate-to-place ratios vary substantially. Retaining historical raw rejections in Neon would put free storage at serious risk. Keep bulk rejects and source observations in private offline Parquet, retain minimal attributable evidence and audited decisions, and rehearse retention against foreign keys before any purge. Keep the authority in V2. Use the read-only local projection when its head and suppression freshness can be proved. A full-schema 300k fit test with representative transaction traffic remains outstanding. Local VPS capacity was not established. No Oracle infrastructure was provisioned or accessed.

## Operating controls

Run **pnpm places:quota-check --usage=.places-data/usage.json --thresholds=70,85,95** from backend. Supply nonnegative numeric values for postgres_bytes, cu_hours_month, neon_transfer_bytes_month, r2_standard_gb_month, class_a_month, class_b_month and worker_requests_day. Explicitly set zero only if measured or the service is unused. The check uses decimal units. It warns at 70%, pauses at 85% and signals stop at 95%. Unknown and pause/stop produce exit code 2. The no-input run returned unknown for all metrics and correctly denied progression. The guard is an operator preflight, not a provider spending cap or a live meter. No continuous polling. Require a fresh check and a repeat with forecast increments before publication. Automatic publication stays off.

The existing notification job runs on a 5,000 ms default interval when enabled. Verify worker enablement, WhatsApp idle backoff, replica count, pending queue, LISTEN sessions, health and startup traffic in an isolated service before enabling. Any periodic SQL can postpone suspension. Even 0.25 CU constantly active for 30 days would require 180 CU-hours. Keep delivery semantics and invitation authorization unchanged. The version endpoint's unchanged-cursor path and Flutter's in-flight synchronization avoid replaying full changes. Shipping immutable R2 objects should avoid one Neon query per archive. Measure idle compute and transfer after controlled rollout.

## 300,000-row capacity rehearsal

The final pilot occupied 144,119,487 bytes, including 88,604,672 bytes of public relations and 9,961,472 bytes of public indexes within that figure. In a rollback-only test, scripts/places-capacity.sql copied the native place and source layouts, generated geometry, indexes and sampled field sizes into temporary tables. It assigned fresh synthetic keys to repeated public pilot rows. See national-pilot/capacity.log.

| 300,000 rows each | Total bytes | Index bytes included | Insert time |
| --- | ---: | ---: | ---: |
| Places | 145,858,560 | 50,987,008 | 12.826 s |
| Provenance | 465,125,376 | 46,841,856 | 7.855 s |
| Combined | 610,983,936 | 97,828,864 | 20.681 s |

Replacing only those two relations in the pilot with the measured temporary ones implies roughly 738 MB including the existing fixed overhead. That exceeds the local 70% warning level. This is a scenario, not measured cloud usage. Repeated names and coordinates favor index compression. Extra provider links, history, write amplification, user tables, moderation, additional areas and review retention can consume the remaining allowance. No production capacity decision is safe from this test. Keep the current authority, store large evidence offline, and trial minimal source fields plus a digest and private archive reference before considering migration. Recheck a full transactional restore with growth, churn and rollback space. The [search comparison](PLACES_BENCHMARK_REPORT.md) supports evaluating the local cache separately.
