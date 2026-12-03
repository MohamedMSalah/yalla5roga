import assert from "node:assert/strict";
import { swaggerSpec } from "../src/config/swagger.js";
import { routeInventory } from "../src/app.js";
import { getMediaConfig } from "../src/config/media.js";

type Operation = {
  operationId: string;
  tags: string[];
  responses: Record<string, object>;
};
const spec = swaggerSpec as {
  tags: Array<{ name: string }>;
  paths: Record<string, Record<string, Operation>>;
};
assert.ok(routeInventory.length, "Express route inventory is required");
const registered = routeInventory.flatMap(({ method, path }) => {
  const template = path.replace(/:(\w+)/g, "{$1}");
  if (path === "/" || path === "/health" || path.startsWith("/api/") || Object.hasOwn(spec.paths, template)) {
    return [method + " " + template];
  }
  return [];
});
// These two documented local storage transports stand in for object storage,
// not JSON application API operations. All other routes must match OpenAPI.
const localStorageTransports = [
  "PUT /api/media/mock-upload/{key}",
  "GET /api/media/mock-download/{key}",
];
const expectedTransports = getMediaConfig().provider === "mock" ? localStorageTransports : [];
assert.deepEqual(
  registered.filter(key => localStorageTransports.includes(key)).sort(),
  [...expectedTransports].sort(),
);
const applicationRoutes = registered.filter(key => !expectedTransports.includes(key));
const documented = Object.entries(spec.paths).flatMap(([path, methods]) =>
  Object.entries(methods).map(([method, operation]) => ({
    key: method.toUpperCase() + " " + path, operation,
  })),
);
const tags = new Set(spec.tags.map(tag => tag.name));
const ids = new Set<string>();
for (const { key, operation } of documented) {
  assert.ok(operation.operationId && !ids.has(operation.operationId), key + " requires a unique operationId");
  ids.add(operation.operationId);
  assert.ok(operation.tags?.length && operation.tags.every(tag => tags.has(tag)), key + " has an unknown tag");
  assert.ok(Object.keys(operation.responses ?? {}).length, key + " requires a response contract");
}
function verifyReferences(value: unknown) {
  if (!value || typeof value !== "object") return;
  for (const [key, item] of Object.entries(value)) {
    if (key === "$ref" && typeof item === "string" && item.startsWith("#/")) {
      const target = item.slice(2).split("/").reduce<unknown>((parent, segment) =>
        (parent as Record<string, unknown> | undefined)?.[segment], spec);
      assert.ok(target, "Unresolved OpenAPI reference " + item);
    } else {
      verifyReferences(item);
    }
  }
}
verifyReferences(spec);
assert.deepEqual(applicationRoutes.sort(), documented.map(row => row.key).sort());
console.log("Express and OpenAPI match for " + applicationRoutes.length + " operations, with unique IDs and valid local references; " + expectedTransports.length + " explicit local storage transports excluded.");
