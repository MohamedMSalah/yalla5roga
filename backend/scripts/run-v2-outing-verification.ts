import { isolatedDatabase } from "../tests/support/isolated-database.js";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { fileURLToPath } from "node:url";

/** Probe the served API against a migrated disposable V2 database. */
export async function runV2OutingVerification(...focusedTests: string[]) {
  if (!isolatedDatabase) {
    throw new Error("Set YALLA_TEST_DATABASE_URL to a migrated disposable loopback yalla_test* database");
  }
  const child = spawn(process.execPath, [
    "--import", "tsx", "--test", "--test-concurrency=1",
    "--import", "./tests/support/isolated-database.ts",
    "./tests/outings-v2-http.test.ts", ...focusedTests,
  ], {
    cwd: fileURLToPath(new URL("../", import.meta.url)), shell: false, stdio: "inherit",
  });
  const [status] = await once(child, "exit");
  if (status !== 0) process.exitCode = typeof status === "number" ? status : 1;
}
