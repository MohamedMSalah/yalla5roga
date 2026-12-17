# Sentry Cloud operations

[Open the administrator dashboard](https://mohamed-salah-0v.sentry.io/dashboard/6889778/) · [Verification and limitations](../audit/MONITORING_CLOUD.md)

## Set up or reconnect

Both projects already exist. For a fresh setup follow these steps once.

1. In Sentry Cloud choose the free Developer plan. Check Settings → Subscription and Usage. Keep paid usage off and the spending budget at zero. Do not enable trials. An automatic new-account trial may show extra features. See [pricing](https://sentry.io/pricing/) and [trial behavior](https://docs.sentry.io/pricing/).
2. Restrict membership to the monitoring administrator. Use MFA and keep public sharing off. In Projects → Create Project select Node.js → Express, name it `yalla5roga-backend` and choose the private team. Repeat with Flutter as `yalla5roga-flutter`. Skip the default alert. The CLI equivalents follow.
3. In each project's Settings → SDK Setup → Client Keys (DSN), copy the public HTTPS DSN. Enable default data scrubbing and IP removal on each project. A mobile DSN is an extractable ingestion key. Rotate it on abuse and rebuild the app. It grants no admin access.
4. Put the DSNs in the ignored root `.env.device` for local work. Use the private production profile or deployment secrets for production. Rebuild Flutter through the project runner. Only the public client allowlist in `scripts/flutter-config.mjs` may reach Dart. Never pass a whole backend profile to Flutter.

~~~sh
sentry auth login
sentry project list "$SENTRY_ORG/"
sentry project create "$SENTRY_ORG/yalla5roga-backend:node-express" --no-default-rules
sentry project create "$SENTRY_ORG/yalla5roga-flutter:flutter" --no-default-rules
sentry dsn list "$SENTRY_ORG/yalla5roga-backend"
sentry dsn list "$SENTRY_ORG/yalla5roga-flutter"
~~~

~~~dotenv
SENTRY_BACKEND_DSN=<public backend DSN>
SENTRY_FLUTTER_DSN=<public Flutter DSN>
SENTRY_RELEASE=<immutable build revision>
APP_VERSION=1.0.0
SENTRY_TRACE_RATE=0.01
SENTRY_DEDUP_SECONDS=60
SENTRY_ERROR_BUDGET_HOUR=3
OBSERVABILITY_ENABLED=1
OBS_LOG_FORMAT=json
OBS_HTTP_LOG_SAMPLE=0
OBS_QUEUE_SIZE=24
FIREBASE_TELEMETRY_ENABLED=true
~~~

Use the same release for artifact upload and runtime. Update the Flutter version tag alongside pubspec on version bumps. The runner sets NODE_ENV and APP_ENV. Leave the format unset for colored development logs. Missing DSNs preserve local operation. Unset trace rate means 100% in development and 1% in production. Health, Swagger and metrics GETs are excluded from backend trace sampling. The server samples independently of caller flags, so traces can be partial.

## Search and triage

Select the time range, environment and project. Open an issue to inspect first and last occurrence, accepted event count, affected versions, severity, pseudonymous users where available, frames, breadcrumbs and linked traces. Use `is:unresolved` and `issue.substatus:regressed`. Assign or acknowledge new issues, archive ignored noise, resolve a fix in the release and review reopened regressions. Sentry owns these states. Counts reflect accepted events after deduplication and quota enforcement.

Search error events by `requestId:<uuid>`, `issueKey:<hash>`, `trace:<trace-id>`, `feature:meetup`, `stage:candidate_ranking`, `errorCode:P2024`, `level:error`, `environment:production`, `release:<revision>` or `version:<version>`. Use a Sentry short ID to open a group. The local issueKey is independent of the Cloud issue number. Find the final HTTP status, latency and route in local completion logs when a failure was reported before response completion.

~~~sh
docker logs --since 30m yalla5roga 2>&1 | jq -R 'fromjson? | select(.requestId == "<uuid>")'
sentry issue list "$SENTRY_ORG/yalla5roga-backend" --query "is:unresolved"
sentry trace view "$SENTRY_ORG/<trace-id>" --fresh
~~~

Production Pino uses UTC ISO time, numeric level (20 debug, 30 info, 40 warning, 50 error, 60 fatal), service, feature, environment, version, release and event. HTTP records add requestId, client correlationId, traceId, spanId, method, endpoint template, status, durationMs, byte counts and DB/auth timing. Failures add exceptionType, errorCode, stack, issueKey and optional HMAC account. The submitted event ID only confirms queueing. Stage logs add result, retry, cpuUs and rssBytes. CPU deltas include concurrent work and RSS covers the whole process. Successful stages use debug level. Routine HTTP completions default to zero sampling in production.

Grouping uses service, feature, event, stable code, exception class and normalized application file/function. Flutter uses type and first application frame, with Sentry native grouping for split-debug frames. Custom keys omit messages, time, line numbers, resources, users, request IDs and releases. Anonymous failures without useful frames have weaker discrimination. HMAC keys rotate on process or app restart, so unique user counts are approximate. The Crashlytics adapter sends to one destination. With no DSN it uses Firebase when collection is enabled. With a DSN the existing zone, platform, framework and repository handlers use Sentry. Native automatic Sentry capture, replay and raw console forwarding are disabled. Flutter collection opt-out disables both adapters.

## Trace boundaries

~~~mermaid
flowchart LR
  Dio -->|sentry-trace| Express
  Express --> Auth --> Controller --> UseCase --> Repository --> Prisma --> PostgreSQL
  UseCase --> Meetup --> Valhalla
  Jobs --> Prisma
  Notifications --> Socket
~~~

The server generates a fresh support UUID, validates nonzero trace and parent IDs, and discards baggage and caller sampling decisions. The Sentry Node provider supplies OpenTelemetry context. Keep the direct OpenTelemetry API version aligned with the SDK provider. AsyncLocalStorage carries request context. CORS exposes X-Request-ID. API bodies retain their contracts.

Explicit spans cover shared owner controllers, selected auth, service and use case boundaries, session reads, Prisma, jobs and notification reads. Other handlers inherit request and database context. PostgreSQL work is represented by Prisma client operations and aggregate engine timings. No raw SQL or Neon server-side tracing. Socket packets get dispatch spans and IDs. ACK metrics cover longer handlers. Persisted outbox and listener delivery can start new traces.

Meetup stages cover session access, authorized location eligibility, shared radius, PostGIS filtering, ranking, privacy decisions and publication. Current ranking is geographic. Isochrones, expansion, matrix and routes are observed only when called. Valhalla receives correlation headers. Its raw routing output stays suppressed. Use backend client spans and retry metrics. No new calls or ranking weights were introduced.

## Alerts and capacity

Two Cloud issue workflows email the private team on first seen, high priority, reappeared or regressed production issues. To recreate, choose Alerts → Create → Issue for each project. Use any of those triggers, an environment tag equal to production, team email and a 60-minute frequency. Repeated unresolved events do not trigger another first-seen email. Verify delivery after deployment.

| Signal | Default | Setting |
| --- | --- | --- |
| Summary and threshold interval | 300 seconds | OBS_HEALTH_SECONDS |
| API errors | 5% 5xx over at least 30 API calls per interval | OBS_ERROR_PERCENT, OBS_MIN_REQUESTS |
| Meetup or routing | 3 failed discovery runs or 3 failed routing stages | OBS_MEETUP_FAILURES, OBS_ROUTING_FAILURES |
| Memory | 90% of cgroup limit or 3072 MiB | OBS_MEMORY_PERCENT, OBS_MEMORY_MIB |
| Disk | 90% of visible filesystem | OBS_DISK_PERCENT, OBS_DISK_PATH |
| Login pattern | 20 login or recovery validation failures per keyed address per minute | OBS_AUTH_FAILURES_MINUTE |
| Threshold cooldown | 60 minutes per condition | OBS_ALERT_COOLDOWN_MIN |

Login success resets the pattern. It is a review signal only. Ordinary 401, 403 and 404 traffic does not identify attacks. DB failures surface from startup, health queries and Prisma. Existing Valhalla checks run on the scheduler. At deployment add the one included Uptime monitor under Monitors → Uptime for public HTTPS `/health/ready`, GET, no credentials, require 200 and notify the owner. Uptime is intentionally pending.

The 15 widgets use sampled spans, grouped issues, errors and `service.health` logs. Sum `tags[requests,number]` for interval totals. Averaged error percentages are unweighted. Latency percentiles are sampled. CPU is per core and can exceed 100%. Container CPU and memory require cgroup v2. Memory percentage requires a finite limit. DB state comes from the last probe. Missing data is not proof of health. Shutdown can lose the last interval.

Developer includes 5,000 errors and 5 million spans monthly at audit time. Defaults allow three errors per API process-hour plus one reserved critical opportunity, 512 recent keys and 24 pending sends. Flutter limits errors to five per run, 128 keys and a transport queue of 12. Per-process limits cannot enforce a monthly budget across devices and restarts. Monitor Usage and lower sampling as needed. Free caps can discard data. There is no automatic purchase or local retry backlog.

Merge `deploy/compose.logging.yaml` with the private production Compose file using service name `app` or copy its logging block to the actual service. Device Compose includes it. Recreate at approved rollout. Defaults are nonblocking json-file, a 1 MiB buffer and three 10 MiB files per container. Set YALLA_LOG_MAX_SIZE and YALLA_LOG_MAX_FILES in Compose interpolation settings. Retention is bounded by bytes. Limit Docker log access to administrators. Check `docker inspect --format '{{json .HostConfig.LogConfig}}' yalla5roga` and observe rollover on a disposable deployment. Cloud retention follows the plan. Keep security audit rows and their existing access and deletion policies separate. No new Neon tables.

## Private release diagnostics

Use clean release CI with the exact revision and compiler used for deployment. Install the official Sentry CLI. In Organization Settings → Auth Tokens create a least-privilege release upload token. Inject SENTRY_AUTH_TOKEN, SENTRY_ORG and SENTRY_RELEASE from masked CI secrets only in the upload step. Never pass the token into Docker, mobile defines, logs or Git. From backend run the following.

~~~sh
pnpm monitoring:maps
pnpm monitoring:artifacts backend
pnpm monitoring:artifacts backend --upload
~~~

Maps include private source under ignored `dist-private/`. Upload uses `app:///dist/` and the release. Do not publish that directory. For Flutter add `--split-debug-info=build/private-symbols` to the normal release build from flutter. Place matching iOS dSYMs there if applicable. From backend run `pnpm monitoring:artifacts flutter` then `pnpm monitoring:artifacts flutter --upload`. Preserve artifacts privately with the release. Verify a fresh staging event after upload.

## Reproduce verification

In backend run `pnpm typecheck` and `pnpm test`. In flutter run `flutter test --no-pub test/core/network`. With the development DSNs and explicit approval for quota-consuming events, run both commands from backend.

~~~sh
pnpm monitoring:verify --send-test-events
pnpm monitoring:verify --send-test-events --flutter
~~~

Fixtures use loopback and Flutter host tests. The test route exists only inside the verification process. Check two matching ranking events, a separate database group, Flutter fatal and nonfatal groups, identical response IDs in Dio and Pino and matching trace IDs in both Cloud projects.
