# Yalla 5roga — Blue-Green Deployment Rehearsal Report

**Date:** 2026-12-25  
**Environment:** Isolated loopback PostgreSQL `18.7` / PostGIS `3.6.4` (`127.0.0.1:55433/yalla_test_bg_rehearsal`), isolated WSL2 Valhalla `3.9.3` (`127.0.0.1:8002`), atomic reverse proxy upstream switching mirroring `/etc/nginx/yalla-upstream.inc`, real Express/Socket.IO child processes, real concurrent HTTP + WebSocket/polling traffic.

---

## 1. Socket.IO Zero-Downtime Strategy Evaluation

| Option | Reliability | Complexity | Extra RAM / Ops | Always Free Fit | Decision |
|---|---|---|---|---|---|
| **A. Existing reconnect + REST reconciliation + PG `LISTEN/NOTIFY`** | Durable events (chat, notifications, catalog, outings, groups) are persisted in PG first; `catalog:changed` and `notification_inbox_changed` broadcast to **both** slots via PG `LISTEN/NOTIFY`. Transient WebSocket disconnect during old-slot drain triggers automatic reconnect + `data:reconcile` REST catch-up. | Low (already built) | **0 MiB extra** | **Excellent** | **SELECTED** |
| B. Redis-backed Socket.IO adapter | Bridges ephemeral in-memory room emits (`outing:typing`, live room push) across Blue+Green during 5s overlap. | Medium-High (new stateful daemon, auth, TLS, monitoring, failure domain) | +150–300 MiB RAM + extra container | Reduced headroom on 2-OCPU / 12 GiB Always Free | **Rejected** (unnecessary for a single steady-state API process with a 5s drain window) |
| C. Full PG `LISTEN/NOTIFY` bus for all Socket.IO events | Bridges room events across 5s overlap without Redis, but adds payload size limits (8 KiB) and serialization/auth-recheck duplication across slots. | Medium | Minimal RAM, higher code/auth risk | Good | **Deferred** (retain current PG `LISTEN/NOTIFY` for `places_catalog_changed` + `notification_inbox_changed`) |

**Key distinction:** **HTTP experienced zero downtime (`0` failed requests out of `106`)**, while **WebSocket clients experienced a brief `90 ms` reconnect** when the old slot gracefully closed sockets on `SIGTERM`. No durable messages were lost or duplicated.

**Impact matrix during 5s Blue/Green overlap:**
- **Chat messages:** Persisted in PostgreSQL before broadcast; zero loss; clients catch up on reconnect via REST.
- **Unread message counts / Invitations / Group & Outing updates / Smart Meetup / Saved locations:** Authoritative in PostgreSQL; `data:reconcile` invalidates stale cursors and triggers REST refresh after reconnect.
- **Typing indicators:** Ephemeral only; dropped during the 5s overlap window (acceptable).
- **Notification events:** Broadcast via PostgreSQL `LISTEN/NOTIFY` (`notification_inbox_changed`) to **both** Blue and Green slots simultaneously.
- **Polling transport & sticky sessions:** No sticky sessions required in steady state (1 active API slot); during the 5s drain window, polling clients hitting the new slot transparently reconnect.

---

## 2. Measured Rehearsal Results

### 2.1 Live Blue → Green Switch Under Concurrent Traffic

| Metric | Measured Value | Target / Verdict |
|---|---|---|
| Total deployment duration (isolated local rehearsal) | **`2,736 ms`** | PASS *(note: Docker pull/health wait on VPS will be longer, ~20–60s)* |
| HTTP requests OK / Failed | **`106` OK / `0` Failed (`0.0%`)** | **PASS (zero HTTP downtime)** |
| HTTP latency P50 / P95 / P99 | **`3.37 ms` / `5.35 ms` / `8.52 ms`** | PASS |
| WebSocket disconnect → reconnect duration | **`90 ms`** | PASS |
| Unauthorized Socket.IO connection rejected | **`true`** | PASS |
| Durable chat messages sent / persisted / lost | **`22` / `22` / `0` lost** | **PASS** |
| WebSocket realtime messages received / duplicates | **`22` / `0` duplicates** | **PASS** |
| HTTP polling realtime messages received | **`22` / `22`** | **PASS** |
| Worker lock handoff duration (graceful `SIGTERM`) | **`154 ms`** | **PASS** |
| Overlapping background worker ticks | **`false` (0 overlap)** | **PASS** |
| Peak DB connections (rehearsal slots) | **`7`** | PASS *(prod overlap budget: ~12–14 / `yalla_app` limit `24` / PG `max_connections=40`)* |
| Orchestrator peak RSS | **`20.7 MiB`** | PASS |

### 2.2 Failure Injection, Automatic Rollback & Manual Rollback

| Scenario | Behavior Verified | Measured Timing / Status |
|---|---|---|
| Candidate startup crash (`crash_on_boot`) | Aborted safely, active slot untouched | `640 ms` |
| Candidate failed readiness check (`503`) | Rejected before Nginx switch, active slot untouched | HTTP `503` |
| Missing required migration (`#29`) | Candidate refused startup, active slot untouched | Exit code `2` |
| Database connection failure | Candidate refused startup, active slot untouched | Connection refused |
| Valhalla failure | Deep health failed (`503`), active slot untouched | HTTP `503` |
| Post-switch regression (`HTTP 500`) | Detected & auto-rolled back to healthy previous slot | **`1,172 ms`** (restored HTTP `200`) |
| Unexpected `SIGKILL` of worker owner | Standby deterministically acquired worker lock | **`84 ms`** |
| Manual rollback (`control rollback backend recover`) | Atomic upstream switch back to prior healthy slot | **`6 ms`** (HTTP `200`) |

### 2.3 Control Script Fail-Closed Guard Tests (WSL2 Ubuntu)

All **14/14** tests in `rehearse-control-validation.sh` passed — including CPU architecture mismatch, candidate image wrong arch, Neon host/URL rejection, wrong DB name, mismatched `API_BASE_URL`, conflicting duplicate env keys, shell injection payload non-execution, symlinked `worker.lock`, invalid `nginx -t`, insufficient memory blocking overlap (no auto in-place replace), `replace` without `--allow-downtime`, and non-internal Docker network rejection.

---

## 3. Background Worker Safety

- Production uses an OS-level `flock` on the shared inode `/etc/yalla5roga/selfhosted/worker.lock` (bind-mounted read-only to `/run/yalla-worker.lock` on **both** Blue and Green slots) verified by `verify_lock_mount()` in `deploy/vps/control`.
- Only the lock holder executes the 7 scheduled jobs (`outing_completion`, `voting_deadlines`, `notification_worker`, `notification_retention`, `media_cleanup`, `meetup_expiry`, `account_deletion`) and writes `/tmp/worker-owner`.
- Standby polls for the lock every `2s` (`server.ts`) and takes over deterministically after graceful `SIGTERM` drain or unexpected `SIGKILL` (kernel releases `flock` immediately on process exit).
- Notification workers use transactional PostgreSQL outbox leases (`outbox_lease_state` constraint) preventing duplicate delivery across restarts.
- `rehearse-blue-green-live.mts` confirmed **`workerOverlap: false`** across graceful handoff (`154 ms`) and **`84 ms`** failover after `SIGKILL`.

---

## 4. Rehearsal Limitations

- Local rehearsal ran Node child processes on Windows loopback with an atomic HTTP/WS proxy mirroring Nginx + PostgreSQL advisory lock mirroring Linux `flock`. A **staging/VPS dry-run** using Docker Engine + real host Nginx + Linux `flock` (`sudo yalla5roga-status` followed by authorized `sudo yalla5roga-update backend local`) remains the final operational verification before serving public users.
- Local container CPU/RAM overhead (`backend-blue` + `backend-green` overlap) was not re-measured inside Docker cgroups on the VPS during this read-only phase; live VPS capacity was verified at `8.8 GiB` available RAM / `4` vCPUs (`~2.2 GiB` peak overlap for two API slots).
