import { extendPlaceBrandsOpenApi } from "./place-brands-openapi.js";

/** Additive catalog contracts augment the existing Places operations and schemas. */
export function extendPlacesOpenApi(spec: any) {
  const ref = (s: string) => ({ $ref: `#/components/schemas/${s}` });
  const response = (schema: any) => ({
    description: "Success",
    content: {
      "application/json": {
        schema: {
          type: "object",
          required: ["success", "data"],
          properties: { success: { type: "boolean" }, data: schema },
        },
      },
    },
  });
  spec.paths["/api/places/compact"] = {post:{
    tags:["Places"],operationId:"compactDiscovery",security:[],
    summary:"Read public cells, nationwide matches or a bounded nearby delta",
    requestBody:{required:true,content:{"application/json":{schema:{type:"object",required:["mode"],
      properties:{mode:{type:"string",enum:["cells","search","nearby"]},text:{type:"string",maxLength:100},
      categories:{type:"array",items:{type:"string"}},governorate:{type:"string",format:"uuid"},area:{type:"string",format:"uuid"},
      brand:{type:"string",format:"uuid"},groups:{type:"array",items:{type:"string"}},vibes:{type:"array",items:{type:"string"}},
      bounds:{type:"array",items:{type:"number"},description:"West, south, east and north. Only applies when search text is empty."},
      cells:{description:"Triples of level (0 through 11), longitude index and latitude index. Step is 0.01 degrees times 2 to the level.",type:"array",maxItems:12,items:{type:"array",items:{type:"integer"}}},
      center:{type:"array",items:{type:"number"},description:"Latitude then longitude"},radius:{type:"integer",minimum:250,maximum:15000},
      limit:{type:"integer",minimum:1,maximum:5000},cursor:{type:"string",format:"uuid"}}},
      example:{mode:"search",text:"متحف"}}}},
    responses:{400:{description:"Invalid compact request"},429:{description:"Request limit exceeded"},200:response({type:"object",required:["revision"],properties:{revision:{type:"string"},limited:{type:"boolean"},
      reset:{type:"boolean"},cursor:{type:"string"},rows:{type:"array",items:{type:"object"}},removed:{type:"array",items:{type:"string"}},
      pages:{type:"array",items:{type:"object"}}}})}
  }};
  spec.paths["/api/places/compact/history"]={post:{tags:["Places"],operationId:"compactHistory",
    summary:"Read up to 1000 personal places with independent retention reasons",
    requestBody:{content:{"application/json":{schema:{type:"object",properties:{cursor:{type:"string",format:"uuid"}}}}}},
    responses:{200:response({type:"object",properties:{cursor:{type:"string"},reset:{type:"boolean"},limited:{type:"boolean"},rows:{type:"array",items:{type:"object",required:["id","available","saved","outing","upcoming","visited","referenced"],properties:{id:{type:"string",format:"uuid"},available:{type:"boolean"},saved:{type:"boolean"},outing:{type:"boolean"},upcoming:{type:"boolean"},visited:{type:"boolean"},referenced:{type:"boolean",description:"Owner has a review or saved location referencing this public place"}}}},removed:{type:"array",items:{type:"string"}}}}),401:{description:"Authentication required"}}}};
  spec.paths["/api/places/changes"] = { get: {
    tags: ["Places"], operationId: "listPlaceCatalogChanges", security: [],
    summary: "Read a page of public place catalog changes",
    description: "Omit cursor to bootstrap. Commit each page and cursor atomically. Records are current public values and null records are tombstones. The default response keeps the original place, brand, category and vibe schema. Opt in to compact for the lightweight place projection and additional taxonomy and geography kinds. On reset_required, compact consumers can keep serving the current catalog until a replacement snapshot or staged replay is ready. A cursor with has_more=false is a checkpoint to resume on the next sync.",
    parameters: [
      { in: "query", name: "cursor", schema: { type: "string", maxLength: 256 } },
      { in: "query", name: "limit", schema: { type: "integer", minimum: 1, maximum: 500, default: 250 } },
      { in: "query", name: "format", schema: { type: "string", enum: ["compact"] }, description: "Opt in to compact catalog schema v1." },
    ],
    responses: {
      200: response({ type: "object", required: ["changes", "cursor", "has_more", "generation", "reset_required"], properties: {
        changes: { type: "array", items: { type: "object", required: ["kind", "id", "record"], properties: {
          kind: { type: "string", enum: ["place", "brand", "category", "vibe", "category_group", "country", "governorate", "area"] },
          id: { type: "string" },
          record: { type: "object", nullable: true, additionalProperties: true },
        } } },
        cursor: { type: "string" },
        has_more: { type: "boolean" },
        generation: { type: "string", format: "uuid" },
        reset_required: { type: "boolean" },
        revision: { type: "string", pattern: "^[0-9]+$", description: "Compact page checkpoint revision." },
        schema_version: { type: "integer", enum: [1] },
        rating_prior: { type: "object", required: ["weight", "sum", "count"], properties: {
          weight: { type: "integer", minimum: 1 },
          sum: { type: "integer", minimum: 0 },
          count: { type: "integer", minimum: 0 },
        } },
      } }),
      400: { description: "Invalid cursor or page size" },
      429: { description: "Rate limit exceeded" },
    },
  } };
  const status = {
    type: "string",
    enum: ["active", "temporarily_closed", "permanently_closed", "unverified"],
  };
  const fields: any = {
    category_id: { type: "string", nullable: true },
    name_ar: { type: "string", nullable: true },
    name_en: { type: "string", nullable: true },
    status,
    source: { type: "string", enum: ["manual", "osm", "overture"] },
    source_type: { type: "string", nullable: true },
    source_id: { type: "string", nullable: true },
    vibes: { type: "array", items: { type: "string" } },
    image_url: { type: "string" },
    opening_hours: { type: "string", nullable: true },
    phone: { type: "string", nullable: true },
    website: { type: "string", nullable: true },
    address: { type: "string", nullable: true },
    city: { type: "string", nullable: true },
    district: { type: "string", nullable: true },
    last_synced_at: { type: "string", format: "date-time", nullable: true },
    last_seen_at: { type: "string", format: "date-time", nullable: true },
  };
  const geography = {
    area_id: { type: "string", format: "uuid" },
    governorate_id: { type: "string", format: "uuid" },
    country_id: { type: "string", format: "uuid" },
    map_pin_asset_key: { type: "string" },
  };
  Object.assign(spec.components.schemas.Place.properties, fields);
  Object.assign(spec.components.schemas.Place.properties, {
    description_ar: { type: "string", nullable: true },
    description_en: { type: "string", nullable: true },
  });
  Object.assign(spec.components.schemas.Place.properties, geography);
  Object.assign(spec.components.schemas.NearbyPlace.properties, geography);
  const rights = {
    type: "object", required: ["license", "source_url", "attribution"], properties: {
      license: { type: "string", maxLength: 128 },
      source_url: { type: "string", format: "uri", maxLength: 2048 },
      attribution: { type: "string", maxLength: 1000 },
    },
  };
  const pricingUnit = { type: "string", enum: ["per_person","per_item","per_group","admission","other"] };
  const schemas = spec.components.schemas;
  Object.assign(schemas.CreatePlaceImageRequest.properties, { rights });
  Object.assign(schemas.PlaceImage.properties, {
    publication_status: { type: "string", enum: ["draft","published","archived"] },
    identity_status: { type: "string", enum: ["pending","verified","rejected"] },
    credit: { type: "object", nullable: true, required: ["provider", "source_url", "license", "license_url", "attribution"], properties: {
      provider: { type: "string" }, source_url: { type: "string", format: "uri" }, license: { type: "string", nullable: true },
      license_url: { type: "string", format: "uri", nullable: true }, attribution: { type: "string", nullable: true },
    } },
  });
  for (const name of ["CreatePlaceRequest","UpdatePlaceRequest"]) {
    Object.assign(schemas[name].properties, { area_id: geography.area_id, cover_image_rights: rights });
  }
  schemas.CreatePlaceRequest.required = [...new Set([...schemas.CreatePlaceRequest.required, "category_id"])];
  schemas.CreatePlaceRequest.description = "Creates a curator-classified venue. Coordinates must resolve to a verified V2 area, or match the supplied area_id.";
  for (const name of ["CreatePlacePriceRequest","PlacePrice"]) schemas[name].properties.pricing_unit = pricingUnit;
  for (const name of ["UpsertPlaceHourRequest","PlaceHour"]) schemas[name].properties.closes_next_day = { type: "boolean" };
  spec.components.schemas.Place.properties.price_level.nullable = true;
  spec.components.schemas.NearbyPlace.properties.price_level.nullable = true;
  spec.components.schemas.SavedPlace.properties.places = {
    type: "object", nullable: true, allOf: [ref("Place")],
    description: "Null when the saved venue is absent from the current public catalog.",
  };
  spec.components.schemas.PlaceCatalogPagination = {
    type: "object",
    required: ["limit", "offset", "has_more", "next_offset"],
    properties: {
      limit: { type: "integer" },
      offset: { type: "integer" },
      has_more: { type: "boolean" },
      next_offset: { type: "integer", nullable: true },
      next_cursor: { type: "string", nullable: true },
      rating_ranking_available: {
        type: "boolean",
        description: "Present for top_rated. False when there are no eligible ratings globally. Unrated catalog matches then appear by ID.",
      },
    },
  };
  spec.components.schemas.PlaceListResponse.allOf.push({
    type: "object",
    properties: { pagination: ref("PlaceCatalogPagination"), attribution: { type: "string" } },
  });
  spec.components.schemas.NearbyPlaceListResponse.allOf.push({
    type: "object",
    properties: { pagination: ref("PlaceCatalogPagination") },
  });
  for (const name of ["CreatePlaceRequest", "UpdatePlaceRequest"])
    if (spec.components.schemas[name])
      Object.assign(
        spec.components.schemas[name].properties,
        Object.fromEntries(
          Object.entries(fields).filter(
            ([k]) =>
              ![
                "source",
                "source_type",
                "source_id",
                "last_synced_at",
                "last_seen_at",
                "image_url",
              ].includes(k),
          ),
        ),
      );
  spec.components.schemas.CatalogDefinition = {
    type: "object",
    required: ["id", "name_en", "name_ar", "icon"],
    properties: {
      id: { type: "string" },
      name_en: { type: "string" },
      name_ar: { type: "string" },
      icon: { type: "string" },
      group_id: { type: "string" },
      map_pin_asset_key: { type: "string", description: "Configured V2 pin asset for a place category." },
      is_active: { type: "boolean" },
    },
  };
  spec.components.schemas.PlaceSyncRun = {
    type: "object",
    required: ["id", "status", "started_at", "complete", "dry_run"],
    properties: {
      id: { type: "string", format: "uuid" },
      status: {
        type: "string",
        enum: ["running", "success", "partial", "dry_run", "failed", "interrupted"],
      },
      started_at: { type: "string", format: "date-time" },
      completed_at: { type: "string", nullable: true, format: "date-time" },
      complete: { type: "boolean" },
      dry_run: { type: "boolean" },
      ...Object.fromEntries(
        [
          "imported_count",
          "updated_count",
          "closed_count",
          "skipped_count",
          "failed_count",
          "processed_count",
        ].map((k) => [k, { type: "integer" }]),
      ),
      error_details: { type: "array", items: { type: "string" } },
      coverage: { type: "object" },
      progress: { type: "object" },
      source: { type: "string", enum: ["osm", "overture"] },
    },
  };
  spec.components.schemas.PlaceSyncResult = {
    type: "object",
    required: ["status","source","complete","processed","inserted","updated","skipped","failed","duplicates","closed","coverage","diagnostics"],
    properties: {
      run_id: { type: "string", format: "uuid", description: "Written run, omitted for a read-only dry run." },
      status: { type: "string", enum: ["success","partial","dry_run"] },
      source: { type: "string", enum: ["overture","osm"] },
      complete: { type: "boolean" },
      coverage: { type: "object", additionalProperties: true },
      diagnostics: { type: "object", additionalProperties: { type: "integer" } },
      ...Object.fromEntries(["processed","inserted","updated","skipped","failed","duplicates","closed"]
        .map(name => [name,{ type: "integer", minimum: 0 }])),
    },
  };
  const list = spec.paths["/api/places"].get;
  list.description =
    "Paged V2 catalog of published, eligible, unsuppressed venues with verified geography. The active filter includes open venues and venues with unknown operational status. OR within categories/vibes and AND across dimensions. Bounds use bbox or all four min/max aliases. Top Rated orders eligible rated venues by Bayesian weighted rating, then rating count descending and place ID ascending. Unrated venues follow by ID. Use next_cursor with unchanged filters, or offset. Attribution covers Overture and OSM.";
  list.parameters = [
    ...(list.parameters ?? []),
    ...Object.entries({
      details: { type: "string", enum: ["true"], description: "Include image, hours and price details for each result." },
      search: { type: "string", maxLength: 120 },
      categories: {
        type: "string",
        description: "Comma-separated category IDs",
      },
      vibes: { type: "string", description: "Comma-separated vibe IDs" },
      country_id: { type: "string", format: "uuid", description: "Active country from /api/places/geography." },
      governorate_id: { type: "string", format: "uuid", description: "Verified governorate from /api/places/geography." },
      area_id: { type: "string", format: "uuid", description: "Verified area from /api/places/geography. Supplied geography IDs intersect the other filters." },
      vibe: { type: "string", enum: ["food", "activity", "outdoor", "movie"] },
      status: { ...status, default: "active" },
      lat: { type: "number", minimum: -90, maximum: 90 },
      lng: { type: "number", minimum: -180, maximum: 180 },
      radiusKm: { type: "number", minimum: 0, maximum: 100 },
      bbox: { type: "string", description: "west,south,east,north; west greater than east crosses the antimeridian" },
      compact: { type: "string", enum: ["true"], description: "Return card and map fields only. Ignored with details=true." },
      sort: { type: "string", enum: ["updated", "name", "distance", "id", "top_rated"], description: "Use id with next_cursor for complete geographic cache synchronization." },
      minRating: { type: "number", minimum: 1, maximum: 5, example: 4.5, description: "Inclusive threshold on the unrounded actual average. Always excludes unrated venues." },
      includeUnrated: { type: "boolean", default: true, description: "Include unrated venues when minRating is absent." },
      limit: { type: "integer", minimum: 1, maximum: 100, default: 50 },
      offset: { type: "integer", minimum: 0, default: 0 },
      cursor: { type: "string", description: "Opaque next_cursor for the same filters/sort" },
      category: { type: "string", description: "Alias for categories" },
      minLat: { type: "number", minimum: -90, maximum: 90 },
      maxLat: { type: "number", minimum: -90, maximum: 90 },
      minLng: { type: "number", minimum: -180, maximum: 180 },
      maxLng: { type: "number", minimum: -180, maximum: 180 },
    }).map(([name, schema]) => ({ in: "query", name, schema })),
  ];
  const staleRanking = { description: "Rating aggregates or prior changed. Restart from the first page." };
  list.responses["409"] = staleRanking;
  const nearby = spec.paths["/api/places/nearby"].get;
  nearby.description = "Search active geocoded venues within the radius. Defaults to closest first. Supports the same Bayesian sort and rating filters as the catalog. Rating-dependent requests include pagination.";
  nearby.parameters.push(
    ...list.parameters.filter((parameter: { name: string }) => ["minRating", "includeUnrated", "cursor"].includes(parameter.name)),
    { in: "query", name: "sort", schema: { type: "string", enum: ["distance", "top_rated"], default: "distance" } },
  );
  nearby.responses["409"] = staleRanking;
  const unauthorized = { $ref: "#/components/responses/Unauthorized" },
    forbidden = { $ref: "#/components/responses/Forbidden" },
    bad = { $ref: "#/components/responses/BadRequest" };
  spec.paths["/api/places/recommendations"] = { get: {
    operationId: "listPlaceRecommendations", tags: ["Places"], security: [],
    summary: "List a rotating sample of active places for Home",
    parameters: [
      { in: "query", name: "limit", schema: { type: "integer", minimum: 1, maximum: 24, default: 8 } },
      { in: "query", name: "lat", description: "Optional nearby center. Supply both coordinates.", schema: { type: "number", minimum: -90, maximum: 90 } },
      { in: "query", name: "lng", description: "Optional nearby center. Supply both coordinates.", schema: { type: "number", minimum: -180, maximum: 180 } },
    ],
    responses: {
      "200": { description: "Lightweight recommendations", content: { "application/json": { schema: {
        type: "object", required: ["success", "data"], properties: {
          success: { type: "boolean" },
          data: { type: "array", items: { type: "object", required: ["id", "name", "cover_image_url"], properties: {
            id: { type: "string", format: "uuid" }, name: { type: "string" },
            name_ar: { type: "string", nullable: true }, name_en: { type: "string", nullable: true },
            area: { type: "string" }, vibe: { type: "string" }, cover_image_url: { type: "string" },
            rating_statistics: ref("PlaceRatingStatistics"),
          } } },
        },
      } } } },
      "400": bad, "500": { $ref: "#/components/responses/InternalServerError" },
    },
  } };
  spec.paths["/api/places/geojson"] = { get: {
    operationId: "getPlacesGeoJson", tags: ["Places"], security: [],
    summary: "Bounded lightweight MapLibre GeoJSON points",
    description: "Requires bbox or all min/max bounds. Coordinates are [longitude,latitude]. Same category/vibe/search/cursor filters as the catalog; maximum 100 points per page.",
    parameters: list.parameters,
    responses: { "200": { description: "GeoJSON FeatureCollection", content: { "application/geo+json": { schema: {
      type: "object", required: ["type", "features", "pagination", "attribution"], properties: {
        type: { type: "string", enum: ["FeatureCollection"] }, attribution: { type: "string" }, pagination: ref("PlaceCatalogPagination"),
        features: { type: "array", items: { type: "object", required: ["type", "geometry", "properties"], properties: {
          type: { type: "string", enum: ["Feature"] }, id: { type: "string", format: "uuid" },
          geometry: { type: "object", required: ["type", "coordinates"], properties: { type: { type: "string", enum: ["Point"] }, coordinates: { type: "array", minItems: 2, maxItems: 2, items: { type: "number" } } } },
          properties: { type: "object", required: ["place_id", "name", "category", "vibes", "icon"], properties: { place_id: { type: "string" }, name: { type: "string" }, category: { type: "string", nullable: true }, vibes: { type: "array", items: { type: "string" } }, icon: { type: "string" } } },
        } } },
      },
    } } } }, "400": bad, "409": staleRanking, "500": { $ref: "#/components/responses/InternalServerError" } },
  } };
  Object.assign(spec.components.schemas.Place.properties, {
    place_hours: { type: "array", items: ref("PlaceHour") },
    place_images: { type: "array", items: ref("PlaceImage") },
    place_prices: { type: "array", items: ref("PlacePrice") },
  });
  const op = (
    operationId: string,
    summary: string,
    data: any,
    secure = false,
  ) => ({
    operationId,
    summary,
    tags: ["Places"],
    security: secure ? [{ bearerAuth: [] }] : [],
    responses: {
      "200": response(data),
      "400": bad,
      ...(secure ? { "401": unauthorized, "403": forbidden } : {}),
      "500": { $ref: "#/components/responses/InternalServerError" },
    },
  });
  for (const kind of ["categories", "vibes"])
    spec.paths[`/api/places/${kind}`] = {
      get: op(
        kind === "categories" ? "listPlaceCategories" : "listPlaceVibes",
        `List active bilingual ${kind}`,
        { type: "array", items: ref("CatalogDefinition") },
      ),
    };
  const geographyItem = (parent?: string) => ({
    type: "object",
    required: ["id", "name_en", "name_ar", ...(parent ? [parent] : [])],
    properties: {
      id: { type: "string", format: "uuid" },
      name_en: { type: "string" }, name_ar: { type: "string" },
      ...(parent ? { [parent]: { type: "string", format: "uuid" } } : {}),
    },
  });
  spec.paths["/api/places/geography"] = { get: op("listPlaceGeography", "List the active catalog geography hierarchy", {
    type: "object", required: ["countries", "governorates", "areas"], properties: {
      countries: { type: "array", items: geographyItem() },
      governorates: { type: "array", items: geographyItem("country_id") },
      areas: { type: "array", items: geographyItem("governorate_id") },
    },
  }) };
  spec.paths["/api/places/licenses"] = { get: op("getPlacesLicenses", "Catalog source attribution, upstream notices and complete license text", { type: "object" }) };
  spec.paths["/api/places/version"] = {
    get: op(
      "getPlacesVersion",
      "Catalog revision for reconnect/resume invalidation",
      { type: "object", required: ["version", "generation", "revision", "cursor"], properties: {
        version: { type: "string", description: "Opaque catalog version for existing clients." },
        generation: { type: "string", format: "uuid" },
        revision: { type: "string", pattern: "^[0-9]+$", description: "Committed V2 revision as a decimal string." },
        cursor: { type: "string", description: "Opaque checkpoint for clients that cache only a subset of the catalog. Submit it to the changes endpoint to read later revisions." },
        compact_schema_version: { type: "integer", enum: [1] },
        rating_prior_weight: { type: "integer", minimum: 1 },
        manifest_url: { type: "string", format: "uri", nullable: true, description: "Retired compatibility field. Always null." },
        manifest_sha256: { type: "string", pattern: "^[a-f0-9]{64}$", nullable: true },
        published_revision: { type: "string", pattern: "^[0-9]+$", nullable: true },
        published_generation: { type: "string", format: "uuid", nullable: true },
        published_at: { type: "string", format: "date-time", nullable: true },
      } },
    ),
  };
  spec.paths["/api/places/version"].get.responses[304] = { description: "Catalog generation and revision match the request ETag." };
  spec.paths["/api/places/sync/status"] = {
    get: op(
      "getPlacesSyncStatus",
      "Curator: manual import history and current run; automatic sync is disabled",
      { type: "object" },
      true,
    ),
  };
  spec.paths["/api/places/sync/history"] = {
    get: {
      ...op(
        "listPlacesSyncHistory",
        "Curator: synchronization logs",
        { type: "array", items: ref("PlaceSyncRun") },
        true,
      ),
      parameters: [
        {
          in: "query",
          name: "limit",
          schema: { type: "integer", maximum: 100, default: 20 },
        },
        {
          in: "query",
          name: "offset",
          schema: { type: "integer", default: 0 },
        },
      ],
    },
  };
  spec.paths["/api/places/sync"] = {
    post: {
      ...op(
        "syncPlaces",
        "Curator: manually synchronize Overture or Geofabrik catalog",
        ref("PlaceSyncResult"),
        true,
      ),
      requestBody: {
        required: false,
        content: {
          "application/json": {
            schema: {
              type: "object",
              additionalProperties: false,
              properties: {
                dryRun: { type: "boolean" },
                source: { type: "string", enum: ["overture", "osm"], default: "overture" },
                city: { type: "string", enum: ["cairo", "giza", "alexandria"] },
                limit: {
                  type: "integer",
                  minimum: 1,
                  description:
                    "Validation only; disables completeness and missing-place accounting. Omit for production.",
                },
              },
            },
          },
        },
      },
      responses: {
        ...op("", "", ref("PlaceSyncResult"), true).responses,
        "409": { description: "Another worker holds the lease" },
      },
    },
  };
  extendPlaceBrandsOpenApi(spec);
}
