import { spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { clientValues } from "./flutter-config.mjs";
import { readEnvironment, rootPath } from "./environment.mjs";

if (process.platform !== "darwin") throw new Error("A signed iOS archive requires macOS and Xcode.");
const env = readEnvironment("production");
const values = clientValues("production", env);
const cwd = rootPath("flutter/");
const settings = spawnSync("xcodebuild", [
  "-project", "ios/Runner.xcodeproj", "-target", "Runner",
  "-configuration", "Release", "-showBuildSettings",
], { cwd, encoding: "utf8" });
const config = settings.stdout ?? "";
const bundle = config.match(/^\s*PRODUCT_BUNDLE_IDENTIFIER = (\S+)$/m)?.[1];
if (settings.status || !bundle || bundle.startsWith("com.example.") ||
    bundle !== values.FIREBASE_IOS_BUNDLE_ID || !/^\s*DEVELOPMENT_TEAM = \S+$/m.test(config) ||
    !/^\s*CODE_SIGN_ENTITLEMENTS = Runner\/Runner.entitlements$/m.test(config)) {
  throw new Error("Verify the Release bundle, Firebase registration, signing team and entitlements.");
}
const symbols = join(homedir(), ".yalla5roga-symbols", "ios", String(Date.now()));
mkdirSync(symbols, { recursive: true, mode: 0o700 });
chmodSync(symbols, 0o700);
const temp = mkdtempSync(join(tmpdir(), "yalla-ios-"));
const file = join(temp, "client.json");
try {
  writeFileSync(file, JSON.stringify(values), { mode: 0o600 });
  const result = spawnSync("flutter", [
    "build", "ipa", "--release", "--obfuscate", "--split-debug-info=" + symbols,
    "--dart-define-from-file=" + file,
  ], { cwd, stdio: "inherit" });
  if (result.error || result.status !== 0) throw new Error("Signed IPA build failed.");
  console.log("Archive the private symbol directory with the matching dSYM:", symbols);
} finally {
  rmSync(file, { force: true });
  rmSync(temp, { recursive: true });
}
