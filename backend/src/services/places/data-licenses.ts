import { readFileSync } from "node:fs";
import { markCache } from "../../monitoring/context.js";
const root = new URL("../../../licenses/", import.meta.url);
export const OVERTURE_ATTRIBUTION_URL = "https://docs.overturemaps.org/attribution/#places";
const reviewedLicenses = ["CDLA-Permissive-2.0", "CC0-1.0", "Apache-2.0", "ODbL-1.0"];
const publishedPlacesLicenses = new Map([
  ...["Meta", "Microsoft", "PinMeTo", "Krick", "RenderSEO", "DAC", "BrightQuery", "Birdeye", "Uberall", "OpenTravel Alliance"]
    .map((name) => [name.toLowerCase().replaceAll(" ", ""), "CDLA-Permissive-2.0"] as const),
  ["foursquare", "Apache-2.0"],
  ["alltheplaces", "CC0-1.0"],
]);

/** The published Places notice supplies terms for a known contributor when the row omits them. */
export function overtureSourceLicense(dataset: string, declared: string | null | undefined) {
  const expected = publishedPlacesLicenses.get(dataset.toLowerCase().replace(/[^a-z0-9]/g,""));
  if (declared == null) return expected ?? null;
  const normalized = reviewedLicenses.find((license) => license.toLowerCase() === declared.toLowerCase());
  return normalized && (!expected || normalized === expected) ? normalized : null;
}
const loadCatalogLicenses = () => ({
  attribution: "Overture Maps Foundation; © OpenStreetMap contributors",
  license_policy: "Source evidence stays separate. OSM-derived catalog data is available under ODbL 1.0; permissive upstream notices remain applicable. Private application/user data is excluded.",
  licenses: [
    { id: "CDLA-Permissive-2.0", url: "https://cdla.dev/permissive-2-0/", text: readFileSync(new URL("CDLA-Permissive-2.0.txt", root), "utf8") },
    { id: "ODbL-1.0", url: "https://opendatacommons.org/licenses/odbl/1-0/", text: readFileSync(new URL("ODbL-1.0.html", root), "utf8") },
    { id: "Apache-2.0", url: "https://www.apache.org/licenses/LICENSE-2.0", text: readFileSync(new URL("Apache-2.0.txt", root), "utf8") },
    { id: "CC0-1.0", url: "https://creativecommons.org/publicdomain/zero/1.0/" },
  ],
  sources: [
    { name: "Overture Maps Foundation", attribution_url: OVERTURE_ATTRIBUTION_URL },
    { name: "OpenStreetMap contributors", attribution_url: "https://www.openstreetmap.org/copyright" },
    { name: "Geofabrik", attribution_url: "https://download.geofabrik.de/africa/egypt.html" },
    { name: "Foursquare", copyright: "© 2026 Foursquare Labs, Inc. All rights reserved.", modifications: "Transformed to the Overture schema and normalized into the Yalla 5roga catalog.", notice_url: "https://opensource.foursquare.com/places-notice-txt/", notice: readFileSync(new URL("Foursquare-NOTICE.html", root), "utf8") },
  ],
});

let cached: ReturnType<typeof loadCatalogLicenses> | undefined;
export function catalogLicenses() {
  if (cached) {
    markCache("hit");
    return cached;
  }
  markCache("miss");
  cached = loadCatalogLicenses();
  return cached;
}
