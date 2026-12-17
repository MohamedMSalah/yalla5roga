// Runtime helper for the unified container image.
import { readFile } from "node:fs/promises";
import { performance } from "node:perf_hooks";

export const startupFile = "/tmp/yalla5roga-startup.json";

async function probe(url, validate, signal) {
  const started = performance.now();
  try {
    const timeout = AbortSignal.timeout(3500);
    const response = await fetch(url, {
      signal: signal ? AbortSignal.any([signal, timeout]) : timeout,
    });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    validate(await response.json());
    return { ok: true, elapsedMs: Math.round(performance.now() - started) };
  } catch (error) {
    return {
      ok: false,
      elapsedMs: Math.round(performance.now() - started),
      error: error.cause?.code ?? error.message,
    };
  }
}

export function checkBackend({ readiness = false, signal } = {}) {
  const path = readiness ? "ready" : "live";
  return probe(`http://127.0.0.1:3000/health/${path}`, (body) => {
    if (body.success !== true) throw new Error("Backend health endpoint did not report success");
  }, signal);
}

export function checkValhalla(signal) {
  return probe("http://127.0.0.1:8002/status", (body) => {
    if (!/^3\.9\.3(?:[-+].+)?$/.test(body.version ?? "") || !(body.tileset_last_modified > 0)) {
      throw new Error("Expected Valhalla 3.9.3 and a loaded graph");
    }
  }, signal);
}

async function readStartup() {
  try {
    return JSON.parse(await readFile(startupFile, "utf8"));
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
    return {};
  }
}

if (import.meta.main) {
  const status = process.argv[2] === "status";
  const [backend, valhalla, startup] = await Promise.all([
    checkBackend({ readiness: !status }),
    checkValhalla(),
    status ? readStartup() : undefined,
  ]);
  console.log(JSON.stringify({ backend, valhalla, startup }));
  process.exitCode = backend.ok && valhalla.ok ? 0 : 1;
}
