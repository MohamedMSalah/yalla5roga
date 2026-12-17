import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmdirSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { setTimeout } from "node:timers/promises";
import { parseEnv } from "node:util";
import { checkDeviceIsolation, readEnvironment, rootPath } from "./environment.mjs";
import { inspectServices, printStatus } from "./docker-yalla5roga-status.mjs";

const cwd = rootPath(".");
const privateCompose = rootPath("deploy/docker/compose.yalla5roga.yaml");
const composePath = existsSync(privateCompose) ? privateCompose : rootPath("deploy/compose.device.yaml");
const project = "yalla5roga-unified";
const app = "yalla5roga";
const service = "app";
const image = "yalla5roga:latest";
const imageLabel = "io.yalla5roga.image=unified";
const hold = "yalla5roga-rebuild-hold";
const projectLabel = `com.docker.compose.project=${project}`;
const lock = rootPath(".yalla5roga-docker.lock");
// The supervisor permits up to 90 seconds for Valhalla and then 120 for Backend startup.
const timeoutMs = 230_000;

function docker(args, { stream = false, allowFailure = false, timeout } = {}) {
  const result = spawnSync("docker", args, { cwd, encoding: "utf8", windowsHide: true, timeout,
    stdio: stream ? "inherit" : ["ignore", "pipe", "pipe"] });
  if (result.error?.code === "ENOENT") throw new Error("Docker CLI is missing. Install Docker Desktop or enable Docker integration for this WSL distribution.");
  if (!allowFailure && (result.status !== 0 || result.error)) {
    throw new Error(`Docker ${args.slice(0, 2).join(" ")} failed${result.status === null ? "" : ` (${result.status})`}.`);
  }
  return result;
}

function compose(args) {
  return docker(["compose", "--project-name", project, "--file", composePath, ...args], { stream: true });
}

function inspectApp() {
  const fields = `{"id":{{json .Id}},"image":{{json .Image}},"state":{{json .State}},` +
    `"ports":{{json .NetworkSettings.Ports}},"project":{{json (index .Config.Labels "com.docker.compose.project")}},` +
    `"service":{{json (index .Config.Labels "com.docker.compose.service")}}}`;
  const result = docker(["container", "inspect", "--format", fields, app], { allowFailure: true, timeout: 8000 });
  if (result.status !== 0) {
    if (/no such (?:object|container)/i.test(result.stderr)) return undefined;
    throw new Error("Cannot inspect the Yalla 5roga container. Check the active Docker context and daemon access.");
  }
  const container = JSON.parse(result.stdout);
  if (container.project !== project || container.service !== service) {
    throw new Error(`Container name ${app} belongs to another stack. Resolve the name collision before running the unified project.`);
  }
  return container;
}

function ensureNoInterruptedRebuild() {
  const result = docker(["container", "ls", "-a", "--filter", `name=^/${hold}$`, "--format", "{{.Names}}"]);
  if (result.stdout.trim()) {
    throw new Error(`An interrupted rebuild is holding an image in ${hold}. Inspect and restore that image if needed before removing the holder.`);
  }
}

function preflight() {
  const configuredPath = process.env.YALLA_DOCKER_ENV_FILE;
  let device;
  if (configuredPath) {
    try {
      device = parseEnv(readFileSync(resolve(dirname(composePath), configuredPath), "utf8"));
    } catch {
      throw new Error("Cannot read YALLA_DOCKER_ENV_FILE. Use an absolute path or a path relative to the active Compose file.");
    }
  } else {
    device = readEnvironment("device");
  }
  checkDeviceIsolation(device, readEnvironment("production", { optional: true }));
  if (!device.DATABASE_URL) throw new Error("Set DATABASE_URL in the selected device environment file.");

  const graph = process.env.GRAPH_VOLUME || "yalla5roga-routing-device_routing_graph";
  if (!docker(["volume", "inspect", "--format", "{{.Name}}", graph], { allowFailure: true }).stdout?.trim()) {
    throw new Error(`Egypt graph volume ${graph} is unavailable. Restore the existing verified graph or set GRAPH_VOLUME to its name.`);
  }
  // Resolve the Compose model before building so invalid configuration cannot displace the current image.
  compose(["config", "--quiet"]);
}

function currentImage() {
  return docker(["image", "ls", "--no-trunc", "--filter", `reference=${image}`, "--format", "{{.ID}}"]).stdout.trim();
}

function build(noCache = false) {
  compose(["build", ...(noCache ? ["--no-cache"] : []), service]);
  if (!currentImage()) throw new Error(`The build completed without loading ${image} into the current Docker daemon.`);
}

function startContainer(replace = false) {
  compose(["up", "--detach", "--no-build", "--pull", "never", ...(replace ? ["--force-recreate"] : []), service]);
}

const exec = (id, command, timeout) => docker(["container", "exec", id, ...command], { allowFailure: true, timeout });
const readStatus = () => inspectServices(inspectApp(), exec);

async function waitForServices(started) {
  const deadline = Date.now() + timeoutMs;
  let status;
  do {
    status = await readStatus();
    if (status.ok || status.blocked) break;
    await setTimeout(2500);
  } while (Date.now() < deadline);
  printStatus(status);
  console.log(`Verification completed in ${((performance.now() - started) / 1000).toFixed(1)} s.`);
  if (!status.ok) throw new Error("Startup verification failed. See the failed checks above and run pnpm docker:yalla5roga:logs.");
}

function removeObsoleteImages() {
  const rows = docker(["image", "ls", "--no-trunc", "--filter", `label=${imageLabel}`,
    "--format", "{{.Repository}}\t{{.Tag}}\t{{.ID}}"]);
  const latest = currentImage();
  const seen = new Set();
  for (const row of rows.stdout.trim().split(/\r?\n/).filter(Boolean)) {
    const [repository, tag, id] = row.split("\t");
    if (!/^sha256:[a-f0-9]{64}$/.test(id)) continue;
    const ref = repository === "<none>" && tag === "<none>" && id !== latest ? id
      : repository === app && tag !== "latest" ? `${repository}:${tag}` : undefined;
    if (!ref || seen.has(ref)) continue;
    seen.add(ref);
    const result = docker(["image", "rm", ref], { allowFailure: true });
    if (result.status === 0) console.log(result.stdout.trim());
    else if (/conflict|in use/i.test(result.stderr ?? "")) console.warn(`Kept ${ref} because it is referenced by another Docker resource.`);
    else throw new Error(`Could not remove obsolete project image ${ref}. Check Docker image state.`);
  }
}

function cleanObsolete() {
  const containers = docker(["container", "ls", "-a", "--filter", `label=${projectLabel}`,
    "--format", "{{.ID}}\t{{.Names}}\t{{.State}}"]);
  for (const row of containers.stdout.trim().split(/\r?\n/).filter(Boolean)) {
    const [id, name, state] = row.split("\t");
    if (name !== app && name !== hold && (state === "exited" || state === "dead")) {
      docker(["container", "rm", id], { stream: true });
    }
  }
  removeObsoleteImages();
  // Match only our private stages and pnpm store on the shared builder.
  docker(["buildx", "prune", "--force", "--filter", "description~=(^\\[yalla5roga-|/var/cache/yalla5roga-pnpm)",
    "--filter", "private=true"], { stream: true });
}

async function rebuild(noCache) {
  const previous = inspectApp();
  preflight();
  const previousImage = previous?.image || currentImage();
  if (previousImage) {
    docker(["container", "create", "--name", hold, "--label", "io.yalla5roga.rebuild-hold=true", "--network", "none",
      "--entrypoint", "/bin/true", previousImage], { stream: true });
  }
  try {
    build(noCache);
    const started = performance.now();
    startContainer(true);
    await waitForServices(started);
  } catch (error) {
    if (!previousImage) throw error;
    console.warn("Replacement failed. Restoring the previous image.");
    try {
      docker(["image", "tag", previousImage, image], { stream: true });
      const failed = inspectApp();
      if (failed?.id !== previous?.id) {
        if (previous?.state.Running) {
          const started = performance.now();
          startContainer(true);
          await waitForServices(started);
        } else {
          if (failed) {
            if (failed.state.Running) docker(["container", "stop", failed.id], { stream: true });
            docker(["container", "rm", failed.id], { stream: true });
          }
          if (previous) compose(["create", "--no-build", service]);
        }
      }
      docker(["container", "rm", hold], { stream: true });
      removeObsoleteImages();
    } catch {
      throw new Error(`Replacement and automatic recovery failed. The previous image remains referenced by ${hold}. Inspect Docker logs and restore it before removing the holder.`);
    }
    throw error;
  }
  if (previousImage) docker(["container", "rm", hold], { stream: true });
  removeObsoleteImages();
}

async function run(action, option) {
  switch (action) {
    case "start": {
      inspectApp();
      preflight();
      if (currentImage()) console.log(`Reusing ${image}.`);
      else build();
      const started = performance.now();
      startContainer();
      await waitForServices(started);
      break;
    }
    case "stop": {
      const container = inspectApp();
      if (container?.state.Running || container?.state.Restarting) {
        docker(["container", "stop", container.id], { stream: true });
      } else console.log("The Yalla 5roga container is already stopped.");
      break;
    }
    case "restart": {
      inspectApp();
      if (!currentImage()) throw new Error(`Missing ${image}. Run pnpm docker:yalla5roga:start to build it.`);
      preflight();
      const started = performance.now();
      startContainer(true);
      await waitForServices(started);
      break;
    }
    case "rebuild":
      await rebuild(option === "--no-cache");
      break;
    case "status": {
      const status = await readStatus();
      printStatus(status);
      if (!status.ok) process.exitCode = 1;
      break;
    }
    case "logs": {
      const container = inspectApp();
      if (!container) throw new Error("No unified container exists. Run pnpm docker:yalla5roga:start first.");
      docker(["container", "logs", "--timestamps", ...(option === "--follow" ? ["--follow"] : []), container.id], { stream: true });
      break;
    }
    case "clean":
      cleanObsolete();
      break;
  }
}

const [action, option, ...extra] = process.argv.slice(2);
const readOnly = action === "status" || action === "logs";
let locked = false;
try {
  if (!["start", "stop", "restart", "rebuild", "status", "logs", "clean"].includes(action) || extra.length ||
      (option && !(action === "rebuild" && option === "--no-cache") && !(action === "logs" && option === "--follow"))) {
    throw new Error("Usage: pnpm docker:yalla5roga:<start|stop|restart|rebuild|status|logs|clean> [--no-cache for rebuild | --follow for logs]");
  }
  const engine = docker(["info", "--format", "{{.OSType}}"], { allowFailure: true, timeout: 12_000 });
  if (engine.status !== 0) throw new Error("Cannot reach Docker. Start Docker Desktop, select its Linux context and check access to the Docker daemon.");
  if (engine.stdout.trim() !== "linux") throw new Error("Yalla 5roga requires the Docker Linux engine. Switch Docker Desktop to Linux containers.");
  if (!readOnly) {
    try {
      mkdirSync(lock);
      locked = true;
    } catch (error) {
      if (error.code !== "EEXIST") throw error;
      throw new Error(`Another project Docker command may be running. If it has exited, check Docker and remove the empty lock directory at ${lock}.`);
    }
    ensureNoInterruptedRebuild();
  }
  await run(action, option);
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
} finally {
  if (locked) rmdirSync(lock);
}
