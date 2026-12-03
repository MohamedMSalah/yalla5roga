import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import test from "node:test";
import type { Prisma } from "@prisma/client";
import sharp from "sharp";
import { downloadCatalogImage } from "../src/services/media/catalog-image-source.js";
import { createPlaceEnrichment, supplementPlaceObservation, writePlaceEnrichment } from "../src/services/places/place-enrichment.js";
import { validatedObservation } from "../src/services/places/import-store.js";
import { checkCommonsImage, commonsFileTitle } from "../src/services/places/place-image-verification.js";

const raml = { type: "node", id: "9379262474", latitude: 31.201175, longitude: 29.901278 };
const oraby = { type: "node", id: "11914887979", latitude: 31.198442, longitude: 29.892732 };
const ramlTitle = "File:Mostafa Gad restaurant branch at Al Iskandar Al Akbar Street, Raml Station, Alexandria.jpg";
const orabyTitle = "File:Mostafa Gad restaurant branch at Ahmed Oraby Square, Alexandria 02.jpg";

function file(title: string, id: number, license = "CC BY 4.0") {
  const fileName = title.slice(5).replace(/ /g, "_");
  return { title, pageid: id, imageinfo: [{
    size: 3100000, mime: "image/jpeg", sha1: "0123456789abcdef0123456789abcdef01234567",
    url: `https://upload.wikimedia.org/wikipedia/commons/a/aa/${encodeURIComponent(fileName)}`,
    descriptionurl: `https://commons.wikimedia.org/wiki/File:${encodeURIComponent(fileName)}`,
    extmetadata: { LicenseShortName: { value: license }, LicenseUrl: { value: "https://creativecommons.org/licenses/by/4.0/" },
      Artist: { value: '<a href="/wiki/User:Marsupium">Marsupium</a>' }, Credit: { value: "Own work" } },
  }] };
}

function statements(branch: typeof raml) {
  return { P9149: [{ rank: "normal", mainsnak: { datavalue: { value: {
    latitude: branch.latitude, longitude: branch.longitude, globe: "http://www.wikidata.org/entity/Q2", precision: .00001,
  } } }, references: [{ snaks: { P11693: [{ datavalue: { value: branch.id } }] } }] }],
  // Commons identifies the chain as the subject. Branch identity comes from the referenced node.
  P180: [{ rank: "normal", mainsnak: { datavalue: { value: { id: "Q111379663" } } } }] };
}

test("Mostafa Gad source-derived fixtures approve each original for its exact branch only", () => {
  for (const [index, [title, branch, other]] of [[ramlTitle, raml, oraby], [orabyTitle, oraby, raml]].entries()) {
    const page = file(title, index + 1);
    page.imageinfo[0]!.url += "?utm_source=commons.wikimedia.org&utm_campaign=imageinfo&utm_content=original";
    const verified = checkCommonsImage(page, statements(branch), branch);
    assert.equal(verified.status, "approved");
    if (verified.status === "approved") {
      assert.equal(verified.image.author, "Marsupium");
      assert.equal(verified.image.license, "CC BY 4.0");
      assert.equal(new URL(verified.image.imageUrl).search, "");
      assert.match(verified.image.attribution, /Marsupium.*CC BY 4\.0/);
    }
    assert.deepEqual(checkCommonsImage(page, statements(branch), other), { status: "withheld", reason: "image_branch_unverified" });
  }
});

test("withholds proximity-only, malformed origin, uncredited and incompatible-license photographs", () => {
  const page = file(ramlTitle, 1);
  assert.equal(checkCommonsImage(page, {}, raml).status, "withheld");
  assert.deepEqual(checkCommonsImage(file(ramlTitle, 1, "CC BY-NC 4.0"), statements(raml), raml), {
    status: "rejected", reason: "image_license_restricted",
    withdrawal: { externalId: "M1", title: ramlTitle, reason: "license_restricted" },
  });
  assert.equal(checkCommonsImage(file(ramlTitle, 1, "Unknown"), statements(raml), raml).status, "rejected");
  page.imageinfo[0]!.extmetadata.Artist.value = "";
  assert.equal(checkCommonsImage(page, statements(raml), raml).status, "rejected");
  page.imageinfo[0]!.url = "https://upload.wikimedia.org.evil.example/picture.jpg";
  assert.equal(checkCommonsImage(page, statements(raml), raml).status, "rejected");
  assert.equal(checkCommonsImage({ ...file(ramlTitle, 1), imageinfo: [{ ...file(ramlTitle, 1).imageinfo[0]!,
    url: `${file(ramlTitle, 1).imageinfo[0]!.url}?other=unexpected`,
  }] }, statements(raml), raml).status, "rejected");
});

test("Commons file-title selection cannot turn arbitrary image tags into outbound requests", () => {
  assert.equal(commonsFileTitle("https://commons.wikimedia.org/wiki/File:Some_photo.jpg"), "File:Some photo.jpg");
  assert.equal(commonsFileTitle("File:Some_photo.jpg"), "File:Some photo.jpg");
  assert.equal(commonsFileTitle("Category:Some photo"), null);
  assert.equal(commonsFileTitle("https://127.0.0.1/wiki/File:Some_photo.jpg"), null);
  assert.equal(commonsFileTitle("https://commons.wikimedia.org@other.example/wiki/File:Some_photo.jpg"), null);
  assert.equal(commonsFileTitle("File:One.jpg|File:Two.jpg"), null);
  assert.equal(commonsFileTitle("https://upload.wikimedia.org/wikipedia/commons/a/aa/Some_photo.jpg"), "File:Some photo.jpg");
});

function observation(branch: typeof raml, photo: string, website: string | null = null) {
  return validatedObservation({ data: {
    source: "osm", source_type: branch.type, source_id: branch.id, source_region: "EG-ALX",
    name: "Mostafa Gad", name_en: "Mostafa Gad", name_ar: null, latitude: branch.latitude,
    longitude: branch.longitude, category_id: "restaurant", status: "active", district: null, area: "", opening_hours: null,
    address: null, description: null, phone: null, website, source_tags: {},
  }, raw: { tags: { wikimedia_commons: photo } }, inferred: [], license: "ODbL-1.0", attribution: "OpenStreetMap contributors" });
}

test("enrichment verifies retrieved bytes, withholds swapped photos and preserves request counts", async ({ mock }) => {
  const bytes = await sharp({ create: { width: 2, height: 3, channels: 3, background: "white" } }).jpeg().toBuffer();
  const first = file(ramlTitle, 1);
  first.imageinfo[0]!.size = bytes.length;
  first.imageinfo[0]!.sha1 = createHash("sha1").update(bytes).digest("hex");
  const second = file(orabyTitle, 2);
  let received = 0;
  mock.method(globalThis, "fetch", async (url: URL) => {
    assert.equal(url.hostname, "commons.wikimedia.org");
    received++;
    if (url.searchParams.get("action") === "query") return Response.json({ query: { pages: [first, second] } });
    return Response.json({ entities: { M1: { statements: statements(raml) }, M2: { statements: statements(oraby) } } });
  });
  const enrichment = createPlaceEnrichment({ photos: true, enrich: [], requestLimit: 3 }, async (source, _limit, options) => {
    assert.equal(source, first.imageinfo[0]!.url);
    assert.deepEqual(options?.allowedHosts, ["upload.wikimedia.org"]);
    return { bytes, mimeType: "image/jpeg" };
  });
  const [matched, swapped] = await enrichment.prepare([observation(raml, ramlTitle), observation(raml, orabyTitle)]);
  assert.equal(matched?.images[0]?.sha256, createHash("sha256").update(bytes).digest("hex"));
  assert.equal(matched?.images[0]?.height, 3);
  assert.equal(swapped?.images.length, 0);
  assert.equal(swapped?.diagnostics.image_branch_unverified, 1);
  assert.equal(received, 2);
  assert.equal(enrichment.metrics().requests, 3);
});

test("image opt-in with exhausted request budget preserves the venue and defers media", async ({ mock }) => {
  const fetchMock = mock.method(globalThis, "fetch", () => { throw new Error("Unexpected outbound request"); });
  const [result] = await createPlaceEnrichment({ photos: true, enrich: [], requestLimit: 0 }).prepare([observation(raml, ramlTitle)]);
  assert.equal(result?.images.length, 0);
  assert.equal(result?.diagnostics.commons_budget_deferred, 1);
  assert.equal(fetchMock.mock.callCount(), 0);
});

test("supplements blank source fields without replacing an existing website", () => {
  const place = observation(raml, ramlTitle, "https://existing.example/");
  const enriched = supplementPlaceObservation(place, { images: [], diagnostics: {}, evidence: {
    overpass: { id: raml.id, type: raml.type, version: 4, timestamp: "2026-12-03T00:00:00Z", license: "ODbL-1.0",
      tags: { website: "https://source.example/", opening_hours: "Mo-Fr 10:00-22:00" } },
  } });
  assert.equal(enriched.place.website, "https://existing.example/");
  assert.equal(enriched.place.opening_hours, "Mo-Fr 10:00-22:00");
  assert.deepEqual(enriched.enrichedFields, ["opening_hours"]);
  assert.deepEqual(enriched.raw.tags, place.raw.tags);
  assert.ok(enriched.raw.enrichment);
});

test("external image transport rejects unapproved, ambiguous and IP literal origins before DNS", async () => {
  for (const origin of ["http://upload.wikimedia.org/file", "https://127.0.0.1/", "https://[::1]/",
    "https://upload.wikimedia.org:8443/file", "https://upload.wikimedia.org/file#fragment",
    "https://upload.wikimedia.org:secret@invalid.example/file", "https://upload.wikimedia.org.invalid.example/file"]) {
    await assert.rejects(downloadCatalogImage(origin, 1024, { allowedHosts: ["upload.wikimedia.org"] }), /outside PLACE_IMAGE_SOURCE_HOSTS/);
  }
});

test("a withdrawn original only changes its own published attachment's provider availability", async () => {
  const placeId = "00000000-0000-4000-8000-000000000001";
  const actions: Prisma.media_provenanceUpdateManyArgs[] = [];
  const tx = { $queryRaw: async () => [raml], media_provenance: {
    updateMany: async (args: Prisma.media_provenanceUpdateManyArgs) => { actions.push(args); return { count: 1 }; },
  } } as unknown as Prisma.TransactionClient;
  assert.equal(await writePlaceEnrichment(tx, placeId, [], [{ externalId: "M1", title: ramlTitle, reason: "original_removed" }]), 1);
  assert.equal(actions[0]?.where?.provider, "wikimedia-commons");
  assert.deepEqual(actions[0]?.where?.provider_asset_id, { in: ["M1", ramlTitle.slice(5).replaceAll(" ", "_")] });
  assert.deepEqual(actions[0]?.where?.media_assets_ref,
    { place_images_via_media_asset_id: { some: { place_id: placeId, publication_status: "published" } } });
  assert.equal(actions[0]?.data.availability_status, "unavailable");
  assert.equal(actions[0]?.data.rights_status, undefined);
});
