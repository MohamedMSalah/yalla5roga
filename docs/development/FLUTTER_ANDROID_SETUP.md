# Flutter Android development

Use a Flutter SDK that supplies Dart `^3.13.3` as required by `flutter/pubspec.yaml`. Install the Android SDK and command-line tools. Use JDK 21 for Flutter, `JAVA_HOME`, and the IDE's Gradle JDK. Keep Android Studio's own runtime at its IDE default. The Gradle wrapper runs the pinned version and emits Java 17 bytecode.

```powershell
flutter --version
flutter doctor --android-licenses
flutter config --list
java -version
Push-Location flutter
flutter pub get
./android/gradlew.bat --version
Pop-Location
flutter devices
```

If Flutter picks a different JVM on Windows, configure the local JDK path explicitly.

```powershell
flutter config --jdk-dir="C:\Program Files\Java\jdk-21"
flutter config --list
```

Flutter's verbose doctor can execute the installed Android emulator binary with
`-version` during Android SDK validation. Use the checks above on SDK
installations that include that binary. Run `flutter doctor -v` with an SDK
that has no emulator executable when the process restriction applies.

## Develop on the physical Android device

Use the Samsung Galaxy A56 over USB or wireless ADB on the Windows development
laptop. Keep AVD creation, startup and fallback disabled in the IDE and in
scripts. Select the exact authorized phone ID. Skip device-dependent checks
when the phone is unavailable. Static analysis, host tests and APK builds can
run with the phone disconnected.

Set the root `.env.device` to a bare origin such as `http://192.168.1.20:3000`
and the matching Firebase Android registration. Start the compatible dedicated
development backend with `pnpm dev:device`. Check its readiness and reachability
from the phone with the host and phone on the same LAN. [Environment profiles](ENVIRONMENT_CONFIGURATION.md)

Enable Developer options and USB debugging, connect a data-capable cable and
accept the authorization prompt on the phone. Run these commands with the
selected Android SDK's `platform-tools` directory on PATH.

```powershell
adb devices -l
flutter devices
```

For wireless ADB, enable **Wireless debugging** on the phone. Connect the PC
and phone to the same network, open **Pair device with pairing code**, and use
its pairing endpoint. Use the separate debugging endpoint from the main
Wireless debugging screen to connect if the device does not appear automatically.

```powershell
adb pair PHONE_IP:PAIRING_PORT
adb connect PHONE_IP:DEBUG_PORT
adb devices -l
flutter devices
```

Use the exact Flutter ID corresponding to the authorized Galaxy A56 entry.
The serial over USB and the address or discovery ID over Wi-Fi can differ. Run
the repository wrapper from the root for an interactive debug session.

```powershell
pnpm run:android:device DEVICE_ID
```

The wrapper verifies the explicit physical Android target before starting
`flutter run -d`. Press `r` for hot reload or `R` for hot restart in that
terminal. In an IDE, select the same connected phone before launching, or
launch with the wrapper and attach the IDE debugger. The VS Code workspaces
hide emulator launch options. [Dart Code settings](https://dartcode.org/docs/settings/#dartfluttershowemulators) · [Android ADB documentation](https://developer.android.com/tools/adb#connect-to-a-device-over-wi-fi)

## Windows Gradle memory

The tracked baseline is in [Android Gradle properties](../../flutter/android/gradle.properties).

```properties
org.gradle.jvmargs=-Xmx1536m -XX:MaxMetaspaceSize=512m -XX:+HeapDumpOnOutOfMemoryError
org.gradle.parallel=false
org.gradle.workers.max=2
org.gradle.daemon=true
org.gradle.daemon.idletimeout=300000
kotlin.daemon.jvmargs=-Xmx512m
```

The two-worker limit and serial project execution reduce peak build pressure.
Gradle keeps a warm daemon for repeated builds and expires it after five
minutes without a build. Kotlin's separate compiler JVM starts only when
needed. A heap limit does not include metaspace, code cache, thread stacks,
native allocations, or other processes. Look at both Windows working sets
and private bytes when checking memory pressure.

Use the same JDK, Gradle wrapper, effective JVM arguments and Gradle user home
across IDE and terminal invocations. Check `$env:GRADLE_USER_HOME`, which
defaults to `$env:USERPROFILE\.gradle`. A user-level `gradle.properties`
overrides corresponding project properties. Review `GRADLE_OPTS`, `JAVA_OPTS`
and Java launcher options for one-off overrides. Keep the tracked values
consistent across tools and preserve unrelated global settings. [Gradle build environment](https://docs.gradle.org/current/userguide/build_environment.html)

From the repository root, preview the cleanup before running it.

```powershell
./scripts/optimize-dev-memory.ps1 -DryRun
./scripts/optimize-dev-memory.ps1
```

The script reports process working sets, private bytes and Gradle status.
It requests a normal Gradle shutdown only when the selected registry's
same-version targets are idle and their logs tie them to this checkout.
It defers for active or uninspectable builds, sessions or shared daemons.
Close active Flutter debug sessions and pause IDE Gradle sync before cleanup.
Run it between builds because Gradle has no atomic idle-only stop command.
The released working-set figure is approximate and can include shared pages.

```powershell
Push-Location flutter/android
./gradlew.bat --version
./gradlew.bat --status
Pop-Location
```

Check the matching daemon logs in `GRADLE_USER_HOME/daemon/<wrapper-version>/`
for build directories, JDKs and effective JVM flags. Gradle uses separate
daemons when the JDK or JVM options differ, the version changes, or compatible
daemons are busy. The wrapper's `--stop` affects every daemon for its version
in the selected Gradle user home. Use the cleanup script for ownership and
activity checks before invoking a stop. [Gradle daemon documentation](https://docs.gradle.org/current/userguide/gradle_daemon.html)

If a repeatable build fails with a JVM memory error, identify the process and
failure first. For Gradle heap exhaustion, try a small increase such as
`-Xmx1792m`; for metaspace exhaustion, raise only the metaspace cap. Raise
`kotlin.daemon.jvmargs` by a small step only for confirmed Kotlin daemon heap
exhaustion. Retest the failing variant and a repeated build with the same
inputs. Measure peak private bytes and available RAM while the development
backend is running. Keep the smallest passing setting and retain the worker
limit. Treat in-process Kotlin as a separate experiment that must pass the
same resource and reliability checks. [Kotlin compiler strategies](https://kotlinlang.org/docs/compiler-execution-strategy.html)

## Build APKs

Run the relevant command from the repository root.

```powershell
pnpm build:apk:device
pnpm build:apk:production
```

Both commands build Release APKs split by ABI under `flutter/build/app/outputs/flutter-apk/`. The `device` flavor uses Android debug signing and can reach the configured development API. The `production` flavor validates the configured release keystore and requires a public HTTPS API origin. Register the signing certificate fingerprints for the Firebase Android registration in use. The build commands do not install or run the artifacts. They also pass the allowlisted `--dart-define-from-file` values for the selected environment; a Release build created directly with `flutter build apk --release` and no defines cannot start the client. [Release runbook](PRODUCTION_DEPLOYMENT.md)

To build only the physical device's `arm64-v8a` Release APK, use the device
flavor with its local debug signer:

```powershell
node scripts/flutter-android.mjs device apk --arm64
```

The APK is written to
`flutter/build/app/outputs/flutter-apk/app-device-arm64-release.apk`.
Production Release never falls back to the debug signer; configure the approved
keystore in ignored `flutter/android/key.properties` before building it. Android
allows an in-place install that preserves app data only when the installed APK
and replacement APK have compatible signing certificates.

For local Debug and Profile compile checks, run these from `flutter/` with a
client-only defines JSON file for the device flavor. Use `--target-platform
android-arm64` when building a single-architecture APK for the Galaxy A56.

```powershell
flutter build apk --debug --flavor device --dart-define-from-file=CLIENT_DEFINES_JSON
flutter build apk --profile --flavor device --dart-define-from-file=CLIENT_DEFINES_JSON
```

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Phone missing, offline or unauthorized | Check `adb devices -l`, unlock the phone and authorize USB debugging. Verify the cable and Windows driver, or reconnect to the current wireless debugging endpoint. |
| Device can launch but the API is unreachable | Check the selected profile, Android flavor, LAN address, workstation firewall and API listener. Use the bare origin so `/api` is appended once by the client. Production requires HTTPS. |
| Firebase startup or phone sign-in fails | Match native registration and allowlisted defines to the same Firebase project, package and signing certificate. Check Phone Auth and the backend's Firebase configuration for that profile. |
| App shows "This build is missing its app configuration" | Reinstall an APK produced by `pnpm build:apk:device`, `pnpm build:apk:production` or `node scripts/flutter-android.mjs device apk --arm64`. The installed build did not receive the allowlisted Dart defines. |
| Gradle reports `No such host is known (dl.google.com)` or dependency download errors | Check DNS and access to the reported Google Maven artifact before retrying. A disabled repository or subsequent Kotlin plugin error can follow the first failed download. |
| Flutter SDK upgrade ends with RPC reset, timeout or `early EOF` | Check `flutter --version` to confirm the installed version. Restore GitHub Git connectivity before retrying. Preserve local SDK edits and dependency caches. |
| AGP 9 Kotlin / DSL migration | AGP 9.1.1, Gradle 9.3.1, built-in Kotlin (`android.builtInKotlin=true`) aligned to KGP 2.4.21, and JDK 21 are the configured toolchain. `android.newDsl=false` remains until Flutter plugins finish the new DSL migration. Production Release still requires ignored `flutter/android/key.properties` (see `key.properties.example`); device Release keeps the debug signer. |

For analyzer, widget and device verification, use the [testing guide](TESTING.md).
