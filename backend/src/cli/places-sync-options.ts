import { defaultGovernorateCodes, egyptGovernorates, governorateForAlias } from "../config/egypt-governorates.js";
import { maxCatalogIntervalSeconds } from "../services/places/sync-schedule.js";

export const primarySources = ["osm", "overture"] as const;
const enrichmentSources = ["overpass", "wikidata"] as const;
export type PrimarySource = (typeof primarySources)[number];
export type EnrichmentSource = (typeof enrichmentSources)[number];
export type ImportMode = "incremental" | "full";

function list(value: string) {
  const items = value.split(",").map(item => item.trim());
  if (items.some(item => !item)) throw new Error("Selections cannot be empty");
  return [...new Set(items)];
}

function providers<T extends string>(value: string, allowed: readonly T[]) {
  return list(value).map(item => {
    const provider = allowed.find(entry => entry === item);
    if (!provider) throw new Error(`Unsupported provider: ${item}`);
    return provider;
  });
}

function integer(value: string | undefined, label: string, maximum = Number.MAX_SAFE_INTEGER) {
  if (value === undefined) return undefined;
  const n = Number(value);
  if (!/^\d+$/.test(value) || !Number.isSafeInteger(n) || n < 1 || n > maximum) {
    throw new Error(`Invalid --${label} value`);
  }
  return n;
}

export function resolveEgyptScope(selection?: readonly string[]) {
  if (!selection) return [...defaultGovernorateCodes];
  if (selection.length === 0) throw new Error("Select at least one governorate");
  const codes = selection.map(alias => {
    const governorate = governorateForAlias(alias);
    if (!governorate) throw new Error(`Unknown Egyptian governorate: ${alias}`);
    return governorate.code;
  });
  return [...new Set(codes)];
}

export function parsePlacesSyncArgs(args: readonly string[]) {
  const flags = new Set(["dry-run", "status", "initial", "sync", "reuse", "all-governorates", "photos",
    "help", "list-governorates", "list-sources", "schedule"]);
  const values = new Set(["source", "sources", "city", "governorate", "governorates", "limit", "batch-size",
    "manifest", "resume", "enrich", "mode", "interval-seconds"]);
  const parsed = new Map<string, string>();
  for (let i = 0; i < args.length; i++) {
    const arg = args[i]!;
    const match = /^--([a-z-]+)(?:=(.*))?$/.exec(arg);
    const name = match?.[1];
    if (!name || (!flags.has(name) && !values.has(name))) throw new Error(`Unknown argument: ${arg}`);
    if (parsed.has(name)) throw new Error(`Repeated argument: --${name}`);
    const inline = match?.[2];
    if (flags.has(name)) {
      if (inline !== undefined) throw new Error(`Flag --${name} takes no value`);
      parsed.set(name, "true");
    } else {
      const value = inline ?? args[++i];
      if (!value?.trim() || value.startsWith("--")) throw new Error(`Missing --${name} value`);
      parsed.set(name, value);
    }
  }
  const get = (key: string) => parsed.get(key);
  const has = (key: string) => parsed.has(key);
  const exclusive = (keys: string[]) => {
    if (keys.filter(has).length > 1) throw new Error(`Conflicting arguments: ${keys.filter(has).map(key => `--${key}`).join(", ")}`);
  };
  exclusive(["city", "governorate", "governorates", "all-governorates"]);
  exclusive(["source", "sources"]);
  exclusive(["initial", "sync", "mode"]);
  exclusive(["help", "list-governorates", "list-sources", "status", "schedule"]);
  const action = (["help", "list-governorates", "list-sources", "status", "schedule"] as const).find(has) ?? "run";
  const allowedActions = action === "status" ? ["status", "source", "sources"] : [action];
  if (action !== "run" && action !== "schedule" && [...parsed.keys()].some(key => !allowedActions.includes(key))) {
    throw new Error(`Unexpected options with --${action}`);
  }
  const city = get("city");
  if (city && !defaultGovernorateCodes.includes(governorateForAlias(city)?.code ?? "")) {
    throw new Error("--city supports Cairo, Giza and Alexandria. Use --governorate for other locations");
  }
  const explicitScope = get("governorates");
  const single = city ?? get("governorate");
  const governorates = has("all-governorates") ? egyptGovernorates.map(g => g.code) :
    resolveEgyptScope(explicitScope ? list(explicitScope) : single ? [single] : undefined);
  const source = get("source");
  const sources = source === "all" ? [...primarySources] :
    providers(get("sources") ?? source ?? "overture", primarySources);
  if (source?.includes(",")) throw new Error("Use --sources for multiple providers");
  const mode = get("mode") ?? (has("initial") ? "full" : "incremental");
  if (mode !== "full" && mode !== "incremental") throw new Error("--mode must be full or incremental");
  const resume = get("resume");
  const manifest = get("manifest");
  const manifests: Partial<Record<PrimarySource, string>> = {};
  if (manifest && sources.length === 1) manifests[sources[0]!] = manifest;
  if (manifest && sources.length > 1) {
    for (const item of list(manifest)) {
      const separator = item.indexOf(":");
      const provider = sources.find(entry => entry === item.slice(0, separator));
      const path = separator > 0 && item.slice(separator + 1);
      if (!provider || !path || manifests[provider]) throw new Error("Use --manifest=osm:path,overture:path for multiple sources");
      manifests[provider] = path;
    }
    if (sources.some(provider => !manifests[provider])) throw new Error("Provide a manifest for every selected source");
  }
  if (resume && (has("dry-run") || action === "schedule" || sources.length !== 1)) {
    throw new Error("Resume requires one provider and a single writable run");
  }
  if (has("interval-seconds") && action !== "schedule") throw new Error("--interval-seconds requires --schedule");
  return {
    action, governorates, sources, allSources: source === "all", mode: mode as ImportMode,
    enrich: get("enrich") ? providers(get("enrich")!, enrichmentSources) : [],
    dryRun: has("dry-run"), photos: has("photos"), reuse: has("reuse"), resume, manifests,
    limit: integer(get("limit"), "limit"), batchSize: integer(get("batch-size"), "batch-size", 1000),
    intervalSeconds: integer(get("interval-seconds"), "interval-seconds", maxCatalogIntervalSeconds),
  };
}
