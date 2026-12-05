// Offline configuration inspection only: no server, cloud requests, or builds.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { networkInterfaces } from "node:os";
import { readEnvironment, rootPath, routingSetting } from "./environment.mjs";
import { clientValues, readClientBuild } from "./flutter-config.mjs";
import { validateReleaseSigning } from "./android-signing.mjs";

const device = readEnvironment("device");
const production = readEnvironment("production", { optional: true });
const issues = [];
let values = {};
try { ({ values } = readClientBuild("device")); }
catch (error) { issues.push(error.message); }
const addresses = Object.values(networkInterfaces()).flat().filter(entry => entry.family === "IPv4" && !entry.internal).map(entry => entry.address);
if (!addresses.includes(URL.parse(device.API_BASE_URL ?? "")?.hostname)) {
  issues.push("Device API_BASE_URL must point to a current LAN address.");
}
try { readClientBuild("production"); }
catch (error) { issues.push(error.message); }
const serverKeys = /^(DATABASE_URL|DIRECT_URL|MONITORING_TOKEN|GRAFANA_ADMIN_PASSWORD|FIREBASE_PRIVATE_KEY|FIREBASE_CLIENT_EMAIL|FIREBASE_API_KEY|R2_.*|WHATSAPP_.*)$/;
assert.ok(Object.keys(values).every(key => !serverKeys.test(key) && !routingSetting.test(key)), "Client file must exclude backend settings");
const assetManifest = readFileSync(rootPath("flutter/pubspec.yaml"), "utf8");
assert.ok(!/^\s*-\s*.*(?:\.env|\.configuration-backups)/m.test(assetManifest), "Profiles must not be Flutter assets");
const mainManifest = readFileSync(rootPath("flutter/android/app/src/main/AndroidManifest.xml"), "utf8");
const deviceManifest = readFileSync(rootPath("flutter/android/app/src/device/AndroidManifest.xml"), "utf8");
const debugManifest = readFileSync(rootPath("flutter/android/app/src/debug/AndroidManifest.xml"), "utf8");
assert.ok(mainManifest.includes('android:usesCleartextTraffic="false"'), "Android must deny HTTP by default");
assert.ok(deviceManifest.includes('android:usesCleartextTraffic="true"') && !debugManifest.includes('android:usesCleartextTraffic="true"'), "HTTP exception must be confined to the device flavor");
const gradle = readFileSync(rootPath("flutter/android/app/build.gradle.kts"), "utf8");
assert.ok(gradle.includes('create("device")') && gradle.includes('create("production")') &&
  gradle.includes('applicationId = "com.example.yalla_5roga"') && !gradle.includes('applicationIdSuffix') &&
  /create\("device"\)\s*\{[^}]*signingConfig = signingConfigs\.getByName\("debug"\)/s.test(gradle) &&
  /create\("production"\)\s*\{[^}]*signingConfig = signingConfigs\.getByName\("release"\)/s.test(gradle) &&
  !/buildTypes\s*\{[\s\S]*?release\s*\{[^}]*signingConfig\s*=/.test(gradle),
  "Both flavors must retain the registered application ID and their distinct release signers");
for (const api of ["", "http://api.example.org", "https://127.0.0.1:3000"]) {
  assert.throws(() => clientValues("production", { ...production, API_BASE_URL: api }), undefined, "Production must reject missing or unsafe API origins");
}
const r2Required = ["R2_ACCOUNT_ID", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY", "R2_BUCKET_NAME"];
const missing = [...r2Required, "EXPECTED_R2_ACCOUNT_ID", "EXPECTED_R2_PRIVATE_BUCKET",
  "EXPECTED_DATABASE_HOST", "EXPECTED_DATABASE_NAME", "EXPECTED_FIREBASE_PROJECT_ID"]
  .filter(key => !production[key]?.trim());
if (missing.length) issues.push(`Missing hosted file settings: ${missing.join(", ")}`);
for (const [mode, config] of [["device", device], ["production", production]]) {
  const privateBucket = config.R2_BUCKET_NAME?.trim();
  const publicBucket = config.R2_PUBLIC_BUCKET_NAME?.trim();
  if (publicBucket && (!privateBucket || privateBucket === publicBucket)) {
    issues.push(`${mode}: R2_PUBLIC_BUCKET_NAME requires a distinct R2_BUCKET_NAME.`);
  }
}
let signing = "configured (file inspection only; signer and Firebase fingerprints require release verification)";
try { validateReleaseSigning(); } catch (error) {
  signing = "incomplete";
  issues.push(error.message);
}
console.log(JSON.stringify({ checks: issues.length ? "action required" : "passed",
  deviceKeys: Object.keys(device).length, productionKeys: Object.keys(production).length,
  sharedDevelopment: device.SHARED_PRODUCTION_SERVICES === "true",
  safeClientVariables: Object.keys(values).length, releaseSigning: signing, issues,
  verification: "offline profiles only" }, null, 2));
if (issues.length) process.exitCode = 1;
