import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdtempSync, readdirSync, writeFileSync, unlinkSync, rmdirSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { delimiter, join } from "node:path";
import { readClientBuild } from "./flutter-config.mjs";
import { rootPath } from "./environment.mjs";
import { validateReleaseSigning } from "./android-signing.mjs";
import { collectReleaseMetadata } from "./release-metadata.mjs";

let temporaryDirectory;
try {
  const [mode, command, deviceId, ...extra] = process.argv.slice(2);
  const arm64Only = command === "apk" && deviceId === "--arm64" && extra.length === 0;
  const universalOnly = command === "apk" && deviceId === "--universal" && extra.length === 0;
  if (!["apk", "aab", "run"].includes(command) || (command === "run" &&
    (mode !== "device" || !/^[\w.:\-]+$/.test(deviceId ?? "") || /^emulator-\d+$/i.test(deviceId))) ||
    (command === "apk" && deviceId && !arm64Only && !universalOnly) ||
    (command === "aab" && (mode !== "production" || deviceId)) || extra.length ||
    (arm64Only && mode !== "device")) {
    throw new Error("Use device apk [--arm64|--universal], production apk [--universal], production aab, or device run <device-id>.");
  }
  const { values, excluded } = readClientBuild(mode);
  if ((command === "apk" || command === "aab") && mode === "production") validateReleaseSigning();
  if (universalOnly) {
    const outDir = rootPath("flutter/build/app/outputs/flutter-apk");
    if (existsSync(outDir)) {
      for (const entry of readdirSync(outDir)) {
        if (/\.(apk|apk\.sha1)$/i.test(entry)) unlinkSync(join(outDir, entry));
      }
    }
  }
  if (command === "aab") {
    const outDir = rootPath("flutter/build/app/outputs/bundle/productionRelease");
    if (existsSync(outDir)) {
      for (const entry of readdirSync(outDir)) {
        if (/\.aab$/i.test(entry)) unlinkSync(join(outDir, entry));
      }
    }
  }
  temporaryDirectory = mkdtempSync(join(tmpdir(), "yalla-client-"));
  const defines = join(temporaryDirectory, "client.json");
  writeFileSync(defines, JSON.stringify(values), { mode: 0o600 });
  const flutterArgs = command === "run" ? ["run", "-d", deviceId, "--debug"] :
    command === "aab" ? ["build", "appbundle", "--release"] :
      ["build", "apk", "--release",
        ...(arm64Only ? ["--target-platform", "android-arm64"] : universalOnly ? [] : ["--split-per-abi"])];
  if (mode === "production") {
    const symbols = join(homedir(), ".yalla5roga-symbols", "android", String(Date.now()));
    flutterArgs.push("--obfuscate", `--split-debug-info=${symbols}`);
    console.log("Store this build's symbols in the private release vault:", symbols);
  }
  flutterArgs.push("--flavor", mode, `--dart-define-from-file=${defines}`);
  const env = { ...process.env };
  for (const key of excluded) delete env[key];
  let executable = "flutter";
  const flutterPrefix = [];
  if (process.platform === "win32") {
    // Pass argv directly to Dart. Invoking flutter.bat through cmd would reparse
    // define values as shell syntax (for example & in an attribution URL).
    const candidates = [process.env.FLUTTER_ROOT && join(process.env.FLUTTER_ROOT, "bin"),
      ...(process.env.Path ?? process.env.PATH ?? "").split(delimiter)].filter(Boolean);
    const bin = candidates.find(dir => existsSync(join(dir, "flutter.bat")));
    if (!bin) throw new Error("Add the Flutter SDK to PATH or set FLUTTER_ROOT.");
    env.FLUTTER_ROOT = join(bin, "..");
    executable = join(bin, "cache", "dart-sdk", "bin", "dart.exe");
    const snapshot = join(bin, "cache", "flutter_tools.snapshot");
    if (!existsSync(executable) || !existsSync(snapshot)) throw new Error("Initialize the Flutter SDK with flutter --version first.");
    flutterPrefix.push(snapshot);
  }
  const options = { env, cwd: rootPath("flutter/") };
  if (command === "run") {
    const inventory = spawnSync(executable, [...flutterPrefix, "devices", "--machine"], {
      ...options, encoding: "utf8", timeout: 30_000,
    });
    let devices;
    try {
      if (inventory.status === 0) devices = JSON.parse(inventory.stdout);
    } catch {
      // A failed or unparseable device query cannot authorize a launch.
    }
    if (!Array.isArray(devices)) {
      throw new Error("Could not verify connected Android devices. Check flutter devices and adb devices -l.");
    }
    if (!devices.some(device => device.id === deviceId && device.isSupported === true &&
      /^android-/.test(device.targetPlatform) && device.emulator === false)) {
      throw new Error("Select the exact ID of an authorized physical Android device from flutter devices.");
    }
  }
  const result = spawnSync(executable, [...flutterPrefix, ...flutterArgs], { ...options, stdio: "inherit" });
  if (result.error) throw new Error("Could not start Flutter.");
  process.exitCode = result.status ?? 1;
  if (result.status === 0 && command === "apk") {
    const builtApks = [];
    if (arm64Only) {
      const flutterApk = rootPath("flutter/build/app/outputs/flutter-apk/app-device-release.apk");
      const apk = rootPath("flutter/build/app/outputs/flutter-apk/app-device-arm64-release.apk");
      if (!existsSync(flutterApk)) throw new Error("Flutter exited successfully but the arm64 APK is missing.");
      copyFileSync(flutterApk, apk);
      builtApks.push(apk);
      console.log(apk);
    } else if (universalOnly) {
      const apk = rootPath(`flutter/build/app/outputs/flutter-apk/app-${mode}-release.apk`);
      if (!existsSync(apk)) throw new Error("Flutter exited successfully but the universal APK is missing.");
      builtApks.push(apk);
      console.log(apk);
    } else {
      for (const abi of ["armeabi-v7a", "arm64-v8a", "x86_64"]) {
        const apk = rootPath(`flutter/build/app/outputs/flutter-apk/app-${mode}-${abi}-release.apk`);
        const flutterApk = rootPath(`flutter/build/app/outputs/flutter-apk/app-${abi}-${mode}-release.apk`);
        if (existsSync(flutterApk)) {
          copyFileSync(flutterApk, apk);
        }
        if (!existsSync(apk)) throw new Error("Flutter exited successfully but an expected split APK is missing.");
        builtApks.push(apk);
        console.log(apk);
      }
    }
    const meta = collectReleaseMetadata({
      target: "flutter",
      arch: arm64Only ? ["arm64-v8a"] : universalOnly ? ["universal (armeabi-v7a, arm64-v8a, x86_64)"] : ["armeabi-v7a", "arm64-v8a", "x86_64"],
      artifacts: builtApks,
    });
    const metaPath = rootPath(`flutter/build/app/outputs/flutter-apk/release-metadata-${mode}.json`);
    writeFileSync(metaPath, JSON.stringify({ ...meta, flavor: mode }, null, 2) + "\n", "utf8");
    console.log("Release metadata:", metaPath);
  } else if (result.status === 0 && command === "aab") {
    const aab = rootPath("flutter/build/app/outputs/bundle/productionRelease/app-production-release.aab");
    if (!existsSync(aab)) throw new Error("Flutter exited successfully but the AAB bundle is missing.");
    console.log(aab);
    const meta = collectReleaseMetadata({
      target: "flutter",
      arch: ["universal (app bundle)"],
      artifacts: [aab],
    });
    const metaPath = rootPath("flutter/build/app/outputs/bundle/productionRelease/release-metadata-production-aab.json");
    writeFileSync(metaPath, JSON.stringify({ ...meta, flavor: mode }, null, 2) + "\n", "utf8");
    console.log("Release metadata:", metaPath);
  }
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
} finally {
  if (temporaryDirectory) {
    const defines = join(temporaryDirectory, "client.json");
    if (existsSync(defines)) unlinkSync(defines);
    rmdirSync(temporaryDirectory);
  }
}
