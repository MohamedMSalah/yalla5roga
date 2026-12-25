// Windows Docker Desktop may walk inaccessible ignored directories while
// matching negated patterns. Stage only the inputs Dockerfile consumes.
import { cpSync, existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { collectReleaseMetadata, detectHostPlatform } from "./release-metadata.mjs";

const args = process.argv.slice(2);
const service = args[0];
if (!["backend", "valhalla", "postgres", "migration"].includes(service)) {
  throw new Error("Usage: node scripts/build-production.mjs <backend|valhalla|postgres|migration> [--platform linux/amd64|linux/arm64] [--manifest <path>] [--previous-release <rev>]");
}
function option(name) {
  const idx = args.indexOf(name);
  return idx === -1 ? undefined : args[idx + 1];
}
const platform = option("--platform") || process.env.YALLA_PLATFORM || detectHostPlatform();
if (!["linux/amd64", "linux/arm64"].includes(platform)) {
  throw new Error(`Unsupported target platform: ${platform}. Use linux/amd64 or linux/arm64.`);
}
const arch = platform.split("/")[1];
const manifestPath = option("--manifest");
const previousRelease = option("--previous-release") || process.env.YALLA_PREVIOUS_RELEASE || "2b60d50";
const root = fileURLToPath(new URL("../", import.meta.url));
const meta = collectReleaseMetadata({ target: service, arch: platform, previousRelease, root });
const revision = process.env.GITHUB_SHA || (meta.dirtyWorkingTree ? `${meta.gitShortSha}-dirty` : meta.gitCommitSha);
const context = mkdtempSync(join(tmpdir(), "yalla5roga-build-"));

try {
  let dockerfile;
  let targetArg;
  let tags;
  const extraBuildArgs = [];

  if (service === "postgres") {
    dockerfile = join(context, "Dockerfile");
    cpSync(join(root, "deploy/db/Dockerfile"), dockerfile);
    tags = [`yalla5roga-postgis:18.7-3.6.4-${arch}`];
    if (existsSync("/etc/ssl/certs/ca-certificates.crt")) {
      extraBuildArgs.push("--secret", "id=ca,src=/etc/ssl/certs/ca-certificates.crt");
    }
  } else {
    const file = service === "valhalla" ? "Dockerfile.valhalla" : "Dockerfile";
    dockerfile = join(context, file);
    targetArg = service;
    for (const parent of ["backend/scripts", "backend/prisma", "scripts", "deploy/vps"]) {
      mkdirSync(join(context, parent), { recursive: true });
    }
    const inputs = service === "valhalla"
      ? ["backend/scripts/valhalla-graph.py", "deploy/vps/egypt.sha256"]
      : service === "migration"
        ? [
            "backend/package.json", "backend/pnpm-lock.yaml",
            "backend/pnpm-workspace.yaml", "backend/licenses",
            "backend/prisma/schema.prisma", "backend/prisma/migrations",
          ]
        : [
            "backend/package.json", "backend/pnpm-lock.yaml",
            "backend/pnpm-workspace.yaml", "backend/tsconfig.json", "backend/src", "backend/licenses",
            "backend/prisma/schema.prisma", "backend/prisma/migrations",
            "scripts/container", "scripts/environment.mjs", "scripts/production-environment.mjs",
          ];
    for (const input of [file, ".dockerignore", ...inputs]) {
      cpSync(join(root, input), join(context, input), { recursive: true });
    }
    tags = service === "migration"
      ? [`yalla5roga-migration:production-${arch}`]
      : [
          `yalla5roga-${service}:production-${arch}`,
          `yalla5roga-${service}:production`,
        ];
  }

  const buildCmd = [
    "buildx", "build", "--load", "--platform", platform,
    ...(targetArg ? ["--target", targetArg] : []),
    "-f", dockerfile, "--provenance=false",
    "--build-arg", `REVISION=${revision}`,
    ...extraBuildArgs,
    "--label", `org.opencontainers.image.revision=${revision}`,
    "--label", `org.opencontainers.image.version=${meta.appVersion}`,
    "--label", `org.opencontainers.image.created=${meta.buildTimestamp}`,
    "--label", `io.yalla5roga.arch=${platform}`,
    "--label", `io.yalla5roga.source_tree_sha256=${meta.sourceTreeFingerprint}`,
    "--label", `io.yalla5roga.dirty=${meta.dirtyWorkingTree}`,
    "--label", `io.yalla5roga.required_migration=${meta.requiredDatabaseMigration ?? ""}`,
    "--label", `io.yalla5roga.previous_release=${meta.previousCompatibleRelease}`,
    ...tags.flatMap(tag => ["-t", tag]),
    context,
  ];
  const result = spawnSync("docker", buildCmd, { stdio: "inherit" });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    process.exitCode = result.status ?? 1;
  } else if (manifestPath) {
    const inspect = spawnSync("docker", ["image", "inspect", "-f", "{{.Id}}", tags[0]], { encoding: "utf8" });
    meta.dockerImageDigest = inspect.status === 0 ? inspect.stdout.trim() : null;
    meta.tags = tags;
    writeFileSync(manifestPath, JSON.stringify(meta, null, 2) + "\n", "utf8");
    console.log(`Wrote build manifest to ${manifestPath}`);
  }
} finally {
  rmSync(context, { recursive: true, force: true });
}
