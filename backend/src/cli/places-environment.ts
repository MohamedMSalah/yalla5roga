export async function loadCatalogEnvironment() {
  const testUrl = process.env.YALLA_TEST_DATABASE_URL;
  if (testUrl) {
    const url = new URL(testUrl);
    if (!["postgres:", "postgresql:"].includes(url.protocol) ||
      !["127.0.0.1", "localhost", "[::1]"].includes(url.hostname) || !/^\/yalla_test[a-z0-9_]*$/.test(url.pathname) ||
      [...url.searchParams.keys()].some(key => !["sslmode", "connection_limit", "pool_timeout", "connect_timeout"].includes(key))) {
      throw new Error("YALLA_TEST_DATABASE_URL must specify a disposable loopback yalla_test database");
    }
    process.env.DATABASE_URL = testUrl;
    process.env.DIRECT_URL = testUrl;
    process.env.NODE_ENV = "test";
    return;
  }
  const profile = process.env.PLACES_ENVIRONMENT ?? "device";
  if (profile !== "device" && profile !== "production") throw new Error("PLACES_ENVIRONMENT must be device or production");
  const path = new URL("../../../scripts/environment.mjs", import.meta.url).href;
  const { loadEnvironment } = await import(path);
  loadEnvironment(profile);
  if (profile === "device" && process.env.SHARED_PRODUCTION_SERVICES === "true") {
    throw new Error("Use an isolated device target or an explicitly configured production catalog environment");
  }
}
