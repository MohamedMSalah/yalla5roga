// Windows Docker Desktop may walk inaccessible ignored directories while
// matching negated patterns. Stage only the inputs Dockerfile consumes.
import { cpSync, mkdirSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const service = process.argv[2];
if (!["backend", "valhalla"].includes(service)) throw new Error("Choose backend or valhalla");
const file = service === "backend" ? "Dockerfile" : "Dockerfile.valhalla";
const root = fileURLToPath(new URL("../", import.meta.url));
const context = mkdtempSync(join(tmpdir(), "yalla5roga-build-"));
try {
  for (const parent of ["backend/scripts", "backend/prisma", "scripts", "deploy/vps"]) {
    mkdirSync(join(context, parent), { recursive: true });
  }
  const inputs = service === "valhalla" ? ["backend/scripts/valhalla-graph.py", "deploy/vps/egypt.sha256"]
    : ["backend/package.json", "backend/pnpm-lock.yaml",
    "backend/pnpm-workspace.yaml", "backend/tsconfig.json", "backend/src", "backend/licenses",
    "backend/prisma/schema.prisma", "backend/prisma/migrations",
    "scripts/container", "scripts/environment.mjs", "scripts/production-environment.mjs"];
  for (const input of [file, ".dockerignore", ...inputs]) {
    cpSync(join(root, input), join(context, input), { recursive: true });
  }
  const result = spawnSync("docker", ["buildx", "build", "--load", "--platform", "linux/arm64",
    "--target", service, "-f", join(context, file), "--provenance=false",
    "--build-arg", "REVISION=" + (process.env.GITHUB_SHA || "local"),
    "-t", "yalla5roga-" + service + ":production", context], { stdio: "inherit" });
  if (result.error) throw result.error;
  process.exitCode = result.status ?? 1;
} finally {
  rmSync(context, { recursive: true, force: true });
}
