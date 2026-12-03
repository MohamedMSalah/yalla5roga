# Run locally and in production

Commands run from the repository root with Node.js 24+, pnpm and the project's Flutter SDK. See [environment configuration](ENVIRONMENT_CONFIGURATION.md).

Database V2 is deployed. The existing backend and client remain offline after legacy database retirement. Use disposable PostgreSQL/PostGIS when porting and testing the application. Use the [cutover plan](../database-v2/application-impact-report.md) for startup gates.

After the compatibility checks and environment setup, use:

```powershell
pnpm check:environments
pnpm dev:device
pnpm build:device
pnpm build:production
```

Both APK commands use `--release --split-per-abi`, select their Android flavor, and send only allowlisted public values in a temporary `--dart-define-from-file` JSON. Both require the approved release signer in ignored `flutter/android/key.properties`. No release signer is currently configured. Production additionally requires a public HTTPS `API_BASE_URL`; its missing URL blocks the build before Flutter starts. Device alone permits HTTP in its Android flavor. Both retain the existing Firebase app and Android application ID.

Outputs are `flutter/build/app/outputs/flutter-apk/app-<device|production>-<armeabi-v7a|arm64-v8a|x86_64>-release.apk`. Successful commands print the absolute paths. No APKs were built by this configuration task. The older `build:apk:device` and `build:apk:production` commands remain aliases.

Use a separate database and Firebase test configuration for development. Run database migrations as a separate release step. Enable production workers after the relevant V2 staging checks pass.

For deployment, supply the final HTTPS `API_BASE_URL`, `CORS_ORIGINS`, ingress-specific `TRUST_PROXY`, existing R2 credentials and expected account/bucket settings. Then build the backend with `pnpm --dir backend build` and start using `pnpm start:production`. Use one long-lived process with TLS ingress and Socket.IO forwarding at `/socket.io`. Database deployment remains a separate authorized release operation. WhatsApp delivery requires valid Business sender configuration; existing share-link flows remain available.

Use the [production runbook](PRODUCTION_DEPLOYMENT.md) for release verification.
