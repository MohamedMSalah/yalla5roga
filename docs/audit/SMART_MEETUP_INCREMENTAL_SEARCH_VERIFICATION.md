> **Historical.** Audit evidence for the recorded revision. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# Smart Meetup incremental search verification

Verified on 29 November 2026 against the Express app's served Swagger contract and disposable PostgreSQL 18.6. Tests exercised authenticated HTTP and Socket.IO with Firebase token verification and routing outcomes controlled by test fixtures.

| Check | Observed behavior |
| --- | --- |
| Initial and subsequent batches | A dense search committed ten venues per successful batch. The fifth brought the accumulated response to exactly 50 distinct place IDs in discovery order. |
| Sparse continuation | A bounded scan committed seven venues and reported `PARTIAL`. Four further batches brought the count to 47. The last batch added three and reported `LIMIT_REACHED`. |
| Exhaustion | A four-venue Giza search reported `EXHAUSTED`. Continuing it left the same four venues. |
| Concurrency and idempotency | Concurrent start requests with one key returned one search and reserved one routing run. Duplicate continuation returned its original batch ID. A competing request with the same cursor received 409. PostgreSQL rejected duplicate ledger entries and position 51. |
| Failure and cancellation | A temporary routing failure and a cancelled batch both preserved the first ten venues. Continuing recovered the remaining capacity. Replaying the old cancellation left a newer batch running. |
| Recovery and authorization | REST recovered status and accumulated results after socket disconnect. An elapsed batch lease became `FAILED` while the earlier batch remained readable. A second accepted group member could join the shared room and received zero requester-only stage events. That member's exact search and calculation lookups returned 404. |
| Configuration and routing | A restart changed the catalog context and cancelled the old in-flight batch. Its stale response added no results. Superseded searches exposed no accumulated recommendations. Updates to the caller's starting point and transportation mode refreshed that caller's estimates and preserved the committed place order. |
| Socket.IO stages | All 12 incremental stage events were observed with search and batch IDs. The geometry event carried an actual configured public governorate boundary and routing progress carried destination counts. |

The focused backend run passed 19 tests. TypeScript validation passed. The Express inventory counted 189 operations, with 187 documented in Swagger and two development media operations outside the contract.

Migration `20261129000300_meetup_incremental_search` applied as the last of 41 migrations on the disposable database. Prisma found no schema difference. The project restore script verified checksums for 62 tables and 2,561 synthetic rows, rehearsed the migration, and rolled back the restore transaction.

The configured Neon target check matched the expected host, database and role and identified its branch and project. Neon reported 35 applied migrations, six pending migrations and an existing checksum mismatch for `20261127000100_meetup_results`. The current migration remains pending on Neon. The local rehearsal used synthetic data. This acceptance run used controlled routing measurements and did not exercise a hosted backend, live routing graph or Flutter client.
