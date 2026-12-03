import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdtemp, unlink, rmdir, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { readSourceArtifact } from "../src/services/places/source-artifact.js";
import { insideBoundary } from "../src/services/places/import-normalization.js";

const sha = (data: string) => createHash("sha256").update(data).digest("hex");
const outline = [[29, 30], [31, 30], [31, 32], [29, 32], [29, 30]];
const hole = [[29.5, 30.5], [29.5, 31.5], [30.5, 31.5], [30.5, 30.5], [29.5, 30.5]];
const area = { type: "FeatureCollection", features: [{ type: "Feature", properties: { region: "EG-ALX" },
  geometry: { type: "MultiPolygon", coordinates: [[outline, hole]] } }] };
const line = (latitude: number, longitude: number, region = "EG-ALX") => JSON.stringify({ region, record: { latitude, longitude } });

test("a point close to a short diagonal segment does not become part of its boundary", () => {
  const polygon = { type: "Polygon", coordinates: [[[29.999, 30], [30, 30], [30.001, 30.001],
    [29.999, 30.001], [29.999, 30]]] };
  assert.equal(insideBoundary(30.0005, 30.0005, polygon), true);
  assert.equal(insideBoundary(30.00050001, 30.0005, polygon), false);
});

test("manifest enforces provenance, exact scope, release and file and boundary integrity", async t => {
  const directory = await mkdtemp(join(tmpdir(), "yalla-artifact-"));
  const paths = [join(directory, "places.ndjson"), join(directory, "boundary.json"), join(directory, "manifest.json")] as const;
  async function artifact(options: { records?: string; boundary?: unknown; metadata?: Record<string, unknown> } = {}) {
    const records = options.records ?? line(30.1, 29.1);
    const boundary = JSON.stringify(options.boundary ?? area);
    const manifest = {
      schema_version: 3, format: "ndjson", source: "overture", release: "2026-11-18.0", country: "EG", upstream_scope: "global",
      complete: true, governorates: ["EG-ALX"], records: { "EG-ALX": 1 }, path: "places.ndjson", boundary_path: "boundary.json",
      boundary_version: sha(boundary), boundary_sha256: sha(boundary), sha256: sha(records), fetched_at: "2026-11-20T00:00:00Z",
      generated_at: "2026-11-20T00:00:00Z", url: "https://example.test/release/2026-11-18.0/", dataset: "Fixture",
      producer_version: "3.0.0", attribution: "Fixture", license: ["CDLA-Permissive-2.0"], extraction_parameters: { fixture: true },
      ...options.metadata,
    };
    await Promise.all([writeFile(paths[0], records), writeFile(paths[1], boundary), writeFile(paths[2], JSON.stringify(manifest))]);
    return readSourceArtifact(paths[2], "overture", ["EG-ALX"]);
  }
  try {
    await t.test("accepts Polygon edge including the edge around a hole", async () => {
      await (await artifact({ records: line(31, 29.5) })).verifyRecords();
    });
    for (const location of [line(31, 30), line(29, 30), line(30.1, 29.1, "EG-C"), line(110, 29.1)]) {
      await t.test(`rejects out-of-scope location ${location}`, async () => {
        await assert.rejects((await artifact({ records: location })).verifyRecords(), /outside its declared governorate/);
      });
    }
    await t.test("rejects mismatched counts and malformed records", async () => {
      await assert.rejects((await artifact({ records: `${line(30.1, 29.1)}\n${line(30.1, 29.1)}` })).verifyRecords(), /record count mismatch/);
      await assert.rejects((await artifact({ records: "{}" })).verifyRecords(), /Invalid source artifact record/);
    });
    for (const metadata of [{ license: ["unknown"] }, { attribution: "" }, { extraction_parameters: {} }, { schema_version: 2 },
      { source: "overpass" }, { release: "2026-11-19.0" }, { governorates: ["EG-C"] },
      { records: { "EG-ALX": 1, "EG-C": 0 } }, { sha256: "a".repeat(64) }, { boundary_sha256: "a".repeat(64) }]) {
      await t.test(`rejects incompatible manifest field ${Object.keys(metadata)[0]}`, async () => {
        await assert.rejects(artifact({ metadata }));
      });
    }
    await t.test("rejects undefined CRS declarations", async () => {
      await assert.rejects(artifact({ boundary: { ...area, crs: { properties: { name: "EPSG:3857" } } } }));
    });
  } finally {
    await Promise.all(paths.map(path => unlink(path)));
    await rmdir(directory);
  }
});
