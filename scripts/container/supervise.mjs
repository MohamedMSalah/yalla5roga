// Runtime helper for the unified container image.
import { spawn } from "node:child_process";
import { rename, rm, writeFile } from "node:fs/promises";
import { performance } from "node:perf_hooks";
import { setTimeout as delay } from "node:timers/promises";
import { checkBackend, checkValhalla, startupFile } from "./health.mjs";

const stopping = new AbortController();
const startup = {};
let backend;
let valhalla;
let shutdownPromise;

function launch(name, command, args, critical = true) {
  console.log(`[supervisor] Starting ${name}`);
  const child = spawn(command, args, { stdio: command === "python3" ? "ignore" : ["ignore", "inherit", "inherit"] });
  child.on("error", (error) => console.error(`[supervisor] ${name}: ${error.code ?? "launch_failed"}`));
  const exited = new Promise((resolve) => {
    child.once("close", (code, signal) => {
      resolve();
      if (critical && !stopping.signal.aborted) {
        void shutdown(`${name} exited with ${signal ?? code ?? "an error"}`, 1);
      }
    });
  });
  return { name, child, exited };
}

async function stop(service, graceMs) {
  if (!service?.child.pid || service.child.exitCode !== null || service.child.signalCode !== null) return;
  service.child.kill("SIGTERM");
  const exited = await Promise.race([
    service.exited.then(() => true),
    delay(graceMs, false, { ref: false }),
  ]);
  if (!exited) {
    console.error(`[supervisor] ${service.name} did not stop within ${graceMs / 1000}s; sending SIGKILL`);
    service.child.kill("SIGKILL");
    await service.exited;
  }
}

function shutdown(reason, exitCode) {
  if (shutdownPromise) return shutdownPromise;
  stopping.abort();
  console.log(`[supervisor] ${reason}; stopping services`);
  shutdownPromise = (async () => {
    await stop(backend, 27000);
    // Valhalla 3.9.3 drains for 28 seconds before its final shutdown phase.
    await stop(valhalla, 35000);
    process.exitCode = exitCode;
  })();
  return shutdownPromise;
}

async function waitFor(name, check, started, timeoutMs) {
  let result;
  do {
    result = await check();
    if (result.ok) {
      const elapsed = Math.round(performance.now() - started);
      console.log(`[supervisor] ${name} responded after ${elapsed} ms`);
      return elapsed;
    }
    await delay(500, undefined, { signal: stopping.signal });
  } while (performance.now() - started < timeoutMs);
  throw new Error(`${name} startup failed (${result.error}); check the service logs and mounted configuration`);
}

async function recordStartup() {
  const temporary = `${startupFile}.tmp`;
  await writeFile(temporary, JSON.stringify(startup), { mode: 0o600 });
  await rename(temporary, startupFile);
}

process.once("SIGTERM", () => void shutdown("Received SIGTERM", 0));
process.once("SIGINT", () => void shutdown("Received SIGINT", 0));

try {
  await rm(startupFile, { force: true });
  stopping.signal.throwIfAborted();
  const valhallaStarted = performance.now();
  const startRouter = () => launch("Valhalla on 127.0.0.1:8002", "python3", [
    "/opt/yalla/valhalla-graph.py", "serve", "--loopback",
  ], false);
  valhalla = startRouter();
  // Keep unrelated APIs online during a routing outage. Never overlap two routers.
  async function monitorRouter() {
    let retry = 1000;
    while (!stopping.signal.aborted) {
      const since = performance.now();
      await valhalla.exited;
      if (stopping.signal.aborted) return;
      if (!backend) return shutdown("Valhalla failed during startup", 1);
      if (performance.now() - since > 60_000) retry = 1000;
      console.error(`[supervisor] Valhalla exited, retrying in ${retry} ms`);
      await delay(retry, undefined, { signal: stopping.signal });
      if (!stopping.signal.aborted) valhalla = startRouter();
      retry = Math.min(30_000, retry * 2);
    }
  }
  void monitorRouter().catch(() => {
    if (!stopping.signal.aborted) void shutdown("Router monitor failed", 1);
  });
  startup.valhallaMs = await waitFor("Valhalla", () => checkValhalla(stopping.signal), valhallaStarted, 90000);
  await recordStartup();
  stopping.signal.throwIfAborted();
  const backendStarted = performance.now();
  backend = launch("Backend on port 3000", process.execPath, [
    "--import", "/opt/yalla/backend-environment.mjs", "dist/server.js",
  ]);
  startup.backendMs = await waitFor("Backend", () => checkBackend({ signal: stopping.signal }), backendStarted, 120000);
  await recordStartup();
  await backend.exited;
} catch (error) {
  if (!stopping.signal.aborted) await shutdown(error.message, 1);
}
await shutdownPromise;
