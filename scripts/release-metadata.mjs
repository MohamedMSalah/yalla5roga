import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { join, posix, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const DEFAULT_ROOT = fileURLToPath(new URL("../", import.meta.url));

const TARGET_INPUTS = {
  backend: [
    "Dockerfile",
    "backend/package.json",
    "backend/pnpm-lock.yaml",
    "backend/pnpm-workspace.yaml",
    "backend/tsconfig.json",
    "backend/src",
    "backend/prisma/schema.prisma",
    "backend/prisma/migrations",
    "scripts/container",
    "scripts/environment.mjs",
    "scripts/production-environment.mjs",
  ],
  valhalla: [
    "Dockerfile.valhalla",
    "backend/scripts/valhalla-graph.py",
    "deploy/vps/egypt.sha256",
  ],
  postgres: [
    "deploy/db/Dockerfile",
    "deploy/db/grants.sql",
    "deploy/compose.postgres.yaml",
  ],
  migration: [
    "Dockerfile",
    "backend/package.json",
    "backend/pnpm-lock.yaml",
    "backend/pnpm-workspace.yaml",
    "backend/prisma/schema.prisma",
    "backend/prisma/migrations",
  ],
  flutter: [
    "flutter/pubspec.yaml",
    "flutter/pubspec.lock",
    "flutter/lib",
    "flutter/android/app/build.gradle.kts",
    "flutter/android/app/src/main/AndroidManifest.xml",
    "scripts/flutter-android.mjs",
    "scripts/flutter-config.mjs",
  ],
};

function gitOutput(root, args) {
  try {
    return execFileSync("git", args, { cwd: root, encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
  } catch {
    return null;
  }
}

function walkFiles(basePath, root, out) {
  if (!existsSync(basePath)) return;
  const stat = statSync(basePath);
  if (stat.isFile()) {
    out.push(basePath);
    return;
  }
  if (!stat.isDirectory()) return;
  const entries = readdirSync(basePath, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name));
  for (const entry of entries) {
    if (entry.name === "node_modules" || entry.name === ".dart_tool" || entry.name === "build" || entry.name === "dist") continue;
    walkFiles(join(basePath, entry.name), root, out);
  }
}

export function computeSourceTreeFingerprint(target, root = DEFAULT_ROOT) {
  const inputs = TARGET_INPUTS[target];
  if (!inputs) throw new Error(`Unknown release target: ${target}`);
  const files = [];
  for (const rel of inputs) walkFiles(join(root, rel), root, files);
  const normalized = [...new Set(files.map(file => ({
    abs: file,
    rel: relative(root, file).split(/[\\/]/).join(posix.sep),
  })))].sort((a, b) => a.rel.localeCompare(b.rel));
  const hash = createHash("sha256");
  for (const file of normalized) {
    const raw = readFileSync(file.abs);
    // Normalize CRLF -> LF for text files so Windows/Linux fingerprints match.
    const isBinary = raw.includes(0);
    const content = isBinary ? raw : Buffer.from(raw.toString("utf8").replaceAll("\r\n", "\n"), "utf8");
    hash.update(file.rel);
    hash.update("\0");
    hash.update(content);
    hash.update("\0");
  }
  return hash.digest("hex");
}

export function sha256File(filePath) {
  return createHash("sha256").update(readFileSync(filePath)).digest("hex");
}

export function latestRequiredMigration(root = DEFAULT_ROOT) {
  const dir = join(root, "backend/prisma/migrations");
  if (!existsSync(dir)) return null;
  const names = readdirSync(dir, { withFileTypes: true })
    .filter(entry => entry.isDirectory())
    .map(entry => entry.name)
    .sort();
  return names.at(-1) ?? null;
}

export function readAppVersion(target, root = DEFAULT_ROOT) {
  if (target === "flutter") {
    const pubspec = readFileSync(join(root, "flutter/pubspec.yaml"), "utf8");
    const match = pubspec.match(/^version:\s*(\S+)/m);
    return match ? match[1] : "unknown";
  }
  if (target === "valhalla") return "3.9.3";
  if (target === "postgres") return "18.7-3.6.4";
  const pkg = JSON.parse(readFileSync(join(root, "backend/package.json"), "utf8"));
  return pkg.version ?? "unknown";
}

export function detectHostPlatform() {
  if (process.arch === "arm64") return "linux/arm64";
  if (process.arch === "x64") return "linux/amd64";
  throw new Error(`Unsupported host CPU architecture: ${process.arch}`);
}

export function collectReleaseMetadata({
  target = "backend",
  arch,
  previousRelease,
  artifacts = [],
  imageDigest = null,
  root = DEFAULT_ROOT,
} = {}) {
  if (!Object.hasOwn(TARGET_INPUTS, target)) throw new Error(`Unknown release target: ${target}`);
  const gitCommitSha = gitOutput(root, ["rev-parse", "HEAD"]) ?? "unknown";
  const gitShortSha = gitOutput(root, ["rev-parse", "--short=7", "HEAD"]) ?? "unknown";
  const status = gitOutput(root, ["status", "--porcelain"]);
  const dirtyWorkingTree = status !== null && status.length > 0;
  const artifactChecksums = {};
  for (const item of artifacts) {
    const resolved = resolve(item);
    if (existsSync(resolved)) artifactChecksums[posix.basename(resolved.replaceAll("\\", "/"))] = sha256File(resolved);
  }
  return {
    schemaVersion: 1,
    target,
    gitCommitSha,
    gitShortSha,
    sourceTreeFingerprint: computeSourceTreeFingerprint(target, root),
    dirtyWorkingTree,
    buildTimestamp: new Date().toISOString(),
    targetArchitecture: arch ?? (target === "flutter" ? ["armeabi-v7a", "arm64-v8a", "x86_64"] : detectHostPlatform()),
    appVersion: readAppVersion(target, root),
    dockerImageDigest: imageDigest,
    artifactChecksums,
    requiredDatabaseMigration: latestRequiredMigration(root),
    previousCompatibleRelease: previousRelease ?? process.env.YALLA_PREVIOUS_RELEASE ?? "2b60d50",
  };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  const flag = name => {
    const idx = args.indexOf(name);
    return idx === -1 ? undefined : args[idx + 1];
  };
  const target = flag("--target") ?? "backend";
  const arch = flag("--arch");
  const previousRelease = flag("--previous-release");
  const imageDigest = flag("--image-digest") ?? null;
  const out = flag("--out");
  const artifactArg = flag("--artifacts");
  const artifacts = artifactArg ? artifactArg.split(",").filter(Boolean) : [];
  const meta = collectReleaseMetadata({ target, arch, previousRelease, artifacts, imageDigest });
  const json = JSON.stringify(meta, null, 2) + "\n";
  if (out) {
    writeFileSync(out, json, "utf8");
    console.log(`Wrote release metadata to ${out}`);
  } else {
    process.stdout.write(json);
  }
}
