/** Runs current catalog verification exclusively against a disposable local V2 database. */
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const target = URL.parse(process.env.YALLA_TEST_DATABASE_URL ?? "");
if (!target || !["postgres:", "postgresql:"].includes(target.protocol) ||
    !["127.0.0.1", "localhost", "[::1]"].includes(target.hostname) ||
    target.pathname !== "/yalla_test_v2_catalog") {
  throw new Error("Set YALLA_TEST_DATABASE_URL to a disposable loopback yalla_test_v2_catalog with the V2 migrations and reference seed");
}
const cwd = fileURLToPath(new URL("../", import.meta.url));
const result = spawnSync(process.execPath, ["--import", "tsx", "--test",
  "--import", "./tests/support/isolated-database.ts", "./tests/catalog-v2.database.test.ts"],
  { cwd, stdio: "inherit" });
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
