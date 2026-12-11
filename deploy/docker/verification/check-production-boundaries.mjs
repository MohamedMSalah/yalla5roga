import assert from "node:assert/strict";
import { once } from "node:events";
import { pathToFileURL } from "node:url";

assert.equal(process.env.NODE_ENV, "production");
const { default: app } = await import(pathToFileURL("/app/backend/dist/app.js"));
const server = app.listen(0, "127.0.0.1");
try {
  await once(server, "listening");
  const { port } = server.address();
  for (const [path, expected] of [
    ["/health/live", 200],
    ["/api-docs/openapi.json", 404],
    ["/metrics", 404],
    ["/health/dependencies", 404],
  ]) {
    const response = await fetch(`http://127.0.0.1:${port}${path}`, { signal: AbortSignal.timeout(5000) });
    assert.equal(response.status, expected, path);
    await response.arrayBuffer();
  }
} finally {
  await new Promise(resolve => server.close(resolve));
}
console.log("Production image exposes liveness and keeps Swagger and unconfigured monitoring private");
