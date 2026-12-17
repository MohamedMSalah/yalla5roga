// Release CI only. Never copy credentials, source maps or debug files into the runtime image.
import { execFileSync } from "node:child_process";
import { lstatSync, readdirSync, realpathSync } from "node:fs";
import { join, resolve } from "node:path";

const [platform, flag] = process.argv.slice(2);
const release = process.env.SENTRY_RELEASE;
if (!["backend", "flutter"].includes(platform) || !release || !/^[\w.+@-]{1,80}$/.test(release)) {
  throw new Error("Choose backend or flutter and set SENTRY_RELEASE to the runtime release.");
}
const dir = resolve(platform === "backend" ? "dist-private" : "../flutter/build/private-symbols");
if (realpathSync(dir) !== dir) throw new Error("Use a dedicated local artifact directory");
function check(folder) {
  let artifacts = 0;
  for (const name of readdirSync(folder)) {
    const file = join(folder, name);
    const stat = lstatSync(file);
    if (stat.isSymbolicLink()) throw new Error("Links are not accepted");
    if (stat.isDirectory()) {
      artifacts += check(file);
      continue;
    }
    if (platform === "backend" && name === "egypt-governorates.json") continue;
    if (
      !stat.isFile() ||
      !(
        platform === "backend"
          ? /\.js(?:\.map)?$/
          : /\.symbols$|\.dSYM[\\/]Contents[\\/](?:Info\.plist|Resources[\\/]DWARF[\\/][\w.-]+)$/
      ).test(file)
    ) {
      throw new Error("Unexpected file in private release directory");
    }
    if (platform === "flutter" || name.endsWith(".map")) artifacts++;
  }
  return artifacts;
}
const count = check(dir);
if (!count) throw new Error("Missing release artifacts");
console.info("Validated", count, "private release files for", platform);
if (flag === "--upload") {
  const { SENTRY_AUTH_TOKEN, SENTRY_ORG } = process.env;
  if (!SENTRY_AUTH_TOKEN || !SENTRY_ORG || !/^[a-z0-9-]+$/.test(SENTRY_ORG))
    throw new Error("Missing CI secrets");
  const env = { ...process.env, SENTRY_URL: "https://sentry.io/", SENTRY_PROJECT: "yalla5roga-" + platform };
  delete env.SENTRY_DSN;
  const args =
    platform === "backend"
      ? [
          "sourcemap",
          "upload",
          dir,
          "--ignore",
          "**/*.json",
          "--release",
          release,
          "--url-prefix",
          "app:///dist/",
          "--wait",
        ]
      : ["debug-files", "upload", dir, "--wait"];
  execFileSync("sentry", args, { env, stdio: "inherit", windowsHide: true });
}
