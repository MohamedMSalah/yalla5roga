import assert from "node:assert/strict";
import { test } from "node:test";
import type { Request, Response } from "express";
import { CatalogController } from "../src/controllers/places/catalog.controller.js";
import { CatalogUseCase } from "../src/usecases/places/catalog.usecase.js";

test("Places opts in to compact changes without changing the legacy request", async t => {
  const catalog = new CatalogUseCase();
  const calls = t.mock.method(catalog, "changes", async () => ({
    changes: [], cursor: "checkpoint", has_more: false,
    generation: "11111111-1111-1111-1111-111111111111", reset_required: false,
  }));
  const controller = new CatalogController(catalog);
  async function call(query: Record<string, string>) {
    let body: { data?: { cursor: string } } | undefined;
    let status = 200;
    const response = {
      setHeader: () => response, set: () => response, vary: () => response,
      status: (value: number) => { status = value; return response; },
      json: (value: typeof body) => { body = value; return response; },
    };
    await controller.changes({ query, acceptsEncodings: () => "identity" } as unknown as Request,
      response as unknown as Response, error => {
      throw error;
    });
    return { status, body };
  }
  for (const query of [{ limit: "1" }, { limit: "1", format: "compact" }]) {
    const result = await call(query as Record<string, string>);
    assert.equal(result.status, 200);
    assert.equal(result.body?.data?.cursor, "checkpoint");
  }
  assert.equal((await call({ format: "unknown" })).status, 400);
  assert.equal((await call({ cursor: "bad!", format: "compact" })).status, 200);
  assert.equal((await call({ cursor: "bad!" })).status, 400);
  assert.deepEqual(calls.mock.calls.map(call => call.arguments), [
    [null, 1, false], [null, 1, true], ["legacy", 250, true],
  ]);
});
