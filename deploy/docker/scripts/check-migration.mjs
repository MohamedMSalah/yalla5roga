import { createRequire } from "node:module";

const require = createRequire("/app/backend/package.json");
const { Client } = require("pg");

try {
  const { DIRECT_URL, DATABASE_URL, EXPECTED_DATABASE_HOST, EXPECTED_DATABASE_NAME,
    EXPECTED_DATABASE_ROLE } = process.env;
  const url = new URL(DIRECT_URL);
  if (DIRECT_URL !== DATABASE_URL || !url.hostname.endsWith(".neon.tech") ||
      url.hostname.includes("-pooler.") || url.hostname !== EXPECTED_DATABASE_HOST ||
      url.pathname !== "/" + EXPECTED_DATABASE_NAME ||
      decodeURIComponent(url.username) !== EXPECTED_DATABASE_ROLE ||
      !EXPECTED_DATABASE_ROLE || !EXPECTED_DATABASE_NAME ||
      url.searchParams.getAll("sslmode").join() !== "verify-full" ||
      [...url.searchParams.keys()].some(key => !["sslmode", "connect_timeout"].includes(key))) {
    throw new Error("Target settings differ from the approved direct Neon migration target");
  }
  const client = new Client({ connectionString: url.href, connectionTimeoutMillis: 10_000 });
  await client.connect();
  try {
    const { rows: [row] } = await client.query("SELECT current_database() AS db, current_user AS role");
    if (row.db !== EXPECTED_DATABASE_NAME || row.role !== EXPECTED_DATABASE_ROLE) throw new Error("Connected identity differs");
  } finally {
    await client.end();
  }
  console.log("Verified direct Neon connection, TLS, database, and migration role");
} catch {
  console.error("Migration target verification failed");
  process.exitCode = 1;
}
