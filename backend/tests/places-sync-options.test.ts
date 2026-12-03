import assert from "node:assert/strict";
import { test } from "node:test";
import { egyptGovernorates } from "../src/config/egypt-governorates.js";
import { parsePlacesSyncArgs } from "../src/cli/places-sync-options.js";

test("the canonical registry provides the default and explicitly nationwide scopes", () => {
  assert.equal(new Set(egyptGovernorates.map(g => g.code)).size, 27);
  for (const governorate of egyptGovernorates) {
    assert.deepEqual(parsePlacesSyncArgs([`--governorate=${governorate.slug}`]).governorates, [governorate.code]);
  }
  assert.deepEqual(parsePlacesSyncArgs([]).governorates, ["EG-C", "EG-GZ", "EG-ALX"]);
  assert.equal(parsePlacesSyncArgs(["--all-governorates"]).governorates.length, 27);
  assert.deepEqual(parsePlacesSyncArgs(["--city=alexandria"]).governorates, ["EG-ALX"]);
  assert.deepEqual(parsePlacesSyncArgs(["--governorates=CAIRO,EG-C,الإسكندرية"]).governorates, ["EG-C", "EG-ALX"]);
  assert.deepEqual(parsePlacesSyncArgs(["--governorates=Giza Governorate,محافظة الإسكندرية"]).governorates, ["EG-GZ", "EG-ALX"]);
});

test("sync selects providers, enrichment and execution mode independently", () => {
  assert.deepEqual(parsePlacesSyncArgs(["--sources=osm,overture,osm"]).sources, ["osm", "overture"]);
  assert.deepEqual(parsePlacesSyncArgs(["--source=all"]).sources, ["osm", "overture"]);
  const run = parsePlacesSyncArgs(["--source=osm", "--enrich=overpass,wikidata", "--photos", "--dry-run", "--initial"]);
  assert.deepEqual(run.enrich, ["overpass", "wikidata"]);
  assert.equal(run.photos, true);
  assert.equal(run.dryRun, true);
  assert.equal(run.mode, "full");
  assert.deepEqual(parsePlacesSyncArgs(["--source=osm", "--manifest=C:/sync/snapshot=1.json"]).manifests,
    { osm: "C:/sync/snapshot=1.json" });
  const worker = parsePlacesSyncArgs(["--schedule", "--dry-run", "--interval-seconds=1", "--manifest=fixture.json"]);
  assert.equal(worker.action, "schedule");
  assert.deepEqual(worker.manifests, { overture: "fixture.json" });
});

test("sync rejects conflicting, unsupported or incomplete arguments", () => {
  for (const args of [
    ["--all-governorates", "--city=cairo"], ["--city=aswan"], ["--governorate=unknown"],
    ["--governorates=cairo, "], ["--governorate=cairo", "--governorate=giza"],
    ["--source=all", "--sources=osm"], ["--source=overpass"], ["--sources=osm,all"],
    ["--initial", "--sync"], ["--mode=something"], ["--dry-run", "--resume=run"],
    ["--status", "--photos"], ["--enrich=arbitrary"], ["--limit=0"], ["--batch-size=1e2"],
    ["--source=all", "--manifest=one.json"], ["--schedule", "--resume=run"],
  ]) assert.throws(() => parsePlacesSyncArgs(args), undefined, args.join(" "));
});
