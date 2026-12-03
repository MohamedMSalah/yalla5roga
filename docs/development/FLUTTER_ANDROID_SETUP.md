# Flutter Android development

Use a Flutter SDK that supplies Dart `^3.13.3` as required by `flutter/pubspec.yaml`. Install the Android SDK, Android Studio or command-line tools, and a JDK supported by the Android toolchain. JDK 21 is the documented local toolchain. Gradle compiles source to Java 17. Check which JVM Flutter selects with `flutter doctor -v`.

```powershell
flutter --version
flutter doctor -v
flutter doctor --android-licenses
cd flutter
flutter pub get
flutter devices
```

If Flutter picks a different JVM on Windows, configure the local JDK path explicitly.

```powershell
flutter config --jdk-dir="C:\Program Files\Java\jdk-21"
flutter doctor -v
```

## Develop on an Android device

1. Set the repository-root `.env.device` with the bare API origin reachable by your device and the matching Firebase Android options and registration. For a physical device, use the development machine's private IPv4 address and the configured port. Verify reachability on the same network. Use a dedicated development backend and resources. [Environment profiles](ENVIRONMENT_CONFIGURATION.md)
2. Start the compatible backend following the [repository quick start](../../README.md). Check its readiness from a device-reachable client before opening the Flutter app.
3. Enable Android developer options and authorize the device. Run `flutter devices` and use its Android device ID in the command below, from the repository root.

```powershell
pnpm run:android:device <device-id>
```

This launches a debug build of the `device` flavor with allowlisted Dart defines. Android and iOS are the current Firebase-supported startup platforms. Hosted and device end-to-end acceptance are tracked in the [V2 cutover](../database-v2/application-impact-report.md).

## Build APKs

Run the relevant command from the repository root.

```powershell
pnpm build:apk:device
pnpm build:apk:production
```

Both commands build Release APKs split by ABI under `flutter/build/app/outputs/flutter-apk/`. The `device` flavor uses Android debug signing and can reach the configured development API. The `production` flavor validates the configured release keystore and requires a public HTTPS API origin. Register the signing certificate fingerprints for the Firebase Android registration in use. The build commands do not install or run the artifacts. [Release runbook](PRODUCTION_DEPLOYMENT.md)

## Troubleshooting

| Symptom | Check |
| --- | --- |
| No devices listed | Confirm the SDK in `flutter doctor -v`. Check USB debugging, device authorization, cable and driver. Restart the emulator if you are using one. |
| Device can launch but the API is unreachable | Check the selected profile, Android flavor, LAN address, workstation firewall and API listener. Use the bare origin so `/api` is appended once by the client. Production requires HTTPS. |
| Firebase startup or phone sign-in fails | Match native registration and allowlisted defines to the same Firebase project, package and signing certificate. Check Phone Auth and the backend's Firebase configuration for that profile. |
| Gradle reports `No such host is known (dl.google.com)` or dependency download errors | Check DNS and access to the reported Google Maven artifact before retrying. A disabled repository or subsequent Kotlin plugin error can follow the first failed download. |
| Flutter SDK upgrade ends with RPC reset, timeout or `early EOF` | Check `flutter --version` to confirm the installed version. Restore GitHub Git connectivity before retrying. Preserve local SDK edits and dependency caches. |
| AGP 9 reports plugin compatibility errors | Retain the existing legacy Kotlin and DSL flags in Android Gradle properties until the app and plugins support the replacement settings. Confirm which plugin failed before changing tooling. |

For analyzer, widget and device verification, use the [testing guide](TESTING.md).
