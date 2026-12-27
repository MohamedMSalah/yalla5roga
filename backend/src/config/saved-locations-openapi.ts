import {
  savedLocationPrivacyModes,
  savedLocationTypes,
  startingLocationSources,
} from "../types/users/saved-location.types.js";

import { routingCapabilities, routingUnavailableReason, transportationModes } from "../types/users/transportation.types.js";
import { savedLocationTypeAliases } from "../validators/users/saved-location.validator.js";

type Schema = Record<string, unknown>;
type Operation = Record<string, unknown>;

export function extendSavedLocationsOpenApi(spec: {
  paths: Record<string, Record<string, Operation>>;
  components: { schemas: Record<string, Schema> };
}) {
  const root = "/api/users/me";
  const uuid = { type: "string", format: "uuid" };
  const text = (maxLength: number) => ({ type: "string", minLength: 1, maxLength });
  const nullable = (schema: Schema) => ({ ...schema, nullable: true });
  const date = { type: "string", format: "date-time" };
  const coordinates = {
    latitude: { type: "number", minimum: -90, maximum: 90 },
    longitude: { type: "number", minimum: -180, maximum: 180 },
  };
  const area = nullable(text(100));
  const mode = { type: "string", enum: transportationModes };
  const storedMode = { ...mode, nullable: true, enum: [...transportationModes, null] };
  const privacy = { type: "string", enum: savedLocationPrivacyModes };
  const groupPermission = {
    type: "object",
    required: ["group_id", "privacy_mode"],
    additionalProperties: false,
    properties: { group_id: uuid, privacy_mode: privacy },
  };
  const input = {
    name: text(100),
    location_type: { type: "string", enum: savedLocationTypes },
    ...coordinates,
    approximate_area: area,
    address: nullable(text(1000)),
    place_id: nullable(uuid),
    preferred_transportation_mode: storedMode,
    privacy_mode: privacy,
    group_permissions: { type: "array", maxItems: 100, items: groupPermission },
  };
  const object = (properties: Record<string, Schema>, required = Object.keys(properties)) => ({
    type: "object", required, properties, additionalProperties: false,
  });
  const saveFields = {
    ...input,
    set_as_default: { type: "boolean", description: "True selects this location in the same transaction. False or omitted preserves the existing default." },
  };
  const patch = {
    type: "object", minProperties: 1, properties: {
      ...saveFields, client_edit_id: uuid, base_updated_at: date,
    }, additionalProperties: false,
    description: "Coordinates must be supplied as a pair. Use null to clear an optional field. Supply both client_edit_id and base_updated_at for a retryable edit with conflict detection.",
  };
  const source = { type: "string", enum: startingLocationSources };
  const exampleId = "37dd17a6-9a69-4c4e-9201-57aad85da9fb";
  const point = { name: "Home", latitude: 30.0444, longitude: 31.2357, approximate_area: "Cairo" };
  const createExample = {
    ...point, location_type: "home", address: null, place_id: null,
    preferred_transportation_mode: null, privacy_mode: "approximate", group_permissions: [],
  };
  const location = {
    ...createExample, id: exampleId, is_default: false,
    created_at: "2026-11-26T10:00:00Z", updated_at: "2026-11-26T10:00:00Z",
  };
  const effective = {
    ...point, source: "saved_location", reference_id: exampleId,
    location_type: "home", place_id: null, preferred_transportation_mode: null,
    privacy_mode: "approximate", is_default: true,
  };
  const ref = (schema: string) => ({ $ref: `#/components/schemas/${schema}` });
  const error = (name: string) => ({ $ref: `#/components/responses/${name}` });
  const json = (schema: Schema, example: unknown) => ({
    content: { "application/json": { schema, example } },
  });
  const body = (schema: Schema, example: unknown) => ({ required: true, ...json(schema, example) });
  const response = (data: Schema, example: unknown, description = "Success") => ({
    description, ...json(object({ success: { type: "boolean" }, data }), { success: true, data: example }),
  });
  const invalid = { 400: error("BadRequest") };
  const missing = { 404: error("NotFound") };
  const firstOnly = {
    type: "boolean",
    description: "Onboarding only. Create the account default atomically or replay its client_id. A different existing default returns 409 even if set_as_default is true.",
  };
  const conflict = { 409: error("Conflict") };
  const params = [{ $ref: "#/components/parameters/UuidId" }];
  const operation = (
    summary: string, operationId: string, responses: Operation, extra: Operation = {},
  ): Operation => ({
    tags: ["Users"], summary, operationId, security: [{ bearerAuth: [] }], ...extra,
    responses: { ...responses, 401: error("Unauthorized"), 500: error("InternalServerError") },
  });
  const empty = {
    type: "object", nullable: true, enum: [null],
  };
  const effectiveSchema = object({
    source: { type: "string", enum: ["saved_location"] }, reference_id: uuid, name: text(100), ...coordinates, approximate_area: area,
    location_type: input.location_type, place_id: input.place_id, preferred_transportation_mode: storedMode,
    privacy_mode: privacy, is_default: { type: "boolean", enum: [true] },
  });
  const account = object({ default_transportation_mode: storedMode });
  const bookmark = object({ preferred_transportation_mode: storedMode });
  const flag = { type: "boolean" };
  Object.assign(spec.components.schemas, {
    TransportationPreferences: account,
    SavedTransportationPreference: bookmark,
    RoutingCapabilities: object({
      mode,
      can_store_preference: flag,
      supports_routes: flag,
      supports_matrices: flag,
      supports_distance: flag,
      supports_duration: flag,
      supports_alternatives: flag,
      supports_isochrones: flag,
      supports_departure_time: flag,
      unavailability_reason_code: {
        type: "string", nullable: true, example: routingUnavailableReason,
        description: "Stable reason code for clients to localize. Null when no unavailability reason applies.",
      },
    }),
    SavedLocation: object({
      ...input, id: uuid, is_default: { type: "boolean" },
      created_at: date, updated_at: date,
    }),
    CreateSavedLocation: object({
      ...saveFields,
      first_location_only: firstOnly,
      client_id: { ...uuid, description: "Stable UUID used to retry a create without inserting another location." },
    }, ["name", "location_type", "latitude", "longitude"]),
    UpdateSavedLocation: patch,
    StartingLocationSelection: object({ source, referenceId: uuid }),
    EffectiveStartingLocation: effectiveSchema,
  });

  const accountExample = { default_transportation_mode: "CAR" };
  const accountResponse = response(ref("TransportationPreferences"), accountExample);
  spec.paths[root + "/transportation-preferences"] = {
    get: operation("Read your default transportation preference", "getTransportationPreferences", {
      200: accountResponse, ...missing,
    }),
    patch: operation("Set or clear your default transportation preference", "updateTransportationPreferences", {
      200: accountResponse, ...invalid, ...missing,
    }, { requestBody: body(ref("TransportationPreferences"), accountExample) }),
  };
  const bookmarkExample = { preferred_transportation_mode: "METRO" };
  spec.paths["/api/places/{id}/save"].patch = operation(
    "Set or clear your bookmark transportation preference", "updateSavedPlaceTransportationPreference", {
      200: response(ref("SavedTransportationPreference"), bookmarkExample), ...invalid, ...missing,
    }, { tags: ["Places"], parameters: params, requestBody: body(ref("SavedTransportationPreference"), bookmarkExample) },
  );
  spec.paths["/api/routing/capabilities"] = {
    get: {
      tags: ["System"],
      summary: "List transportation preference and routing support by mode",
      description: "Calculation support reflects the configured engine. The Egypt road graph supports car, motorcycle and walking. Metro requires transit data.",
      operationId: "getRoutingCapabilities",
      security: [],
      responses: {
        200: response({ type: "array", items: ref("RoutingCapabilities") }, routingCapabilities),
      },
    },
  };

  const saved = response(ref("SavedLocation"), location);
  const cleared = response(empty, null);
  const canonical = "/api/users/cuser/locations";
  const canonicalExample = "/api/users/cuser/location-preferences";
  const canonicalParams = [{ name: "locationId", in: "path", required: true, schema: uuid }];
  const aliases = {
    type: { type: "string", enum: Object.keys(savedLocationTypeAliases) },
    setAsDefault: { type: "boolean" },
  };
  const canonicalCreate = {
    ...object({ ...saveFields, client_id: uuid, first_location_only: firstOnly, ...aliases }, ["name", "latitude", "longitude"]),
    anyOf: [{ required: ["type"] }, { required: ["location_type"] }],
  };
  const canonicalUpdate = { ...patch, properties: { ...patch.properties, ...aliases } };
  const selection = object({ defaultLocationId: nullable(uuid), defaultLocation: nullable(effectiveSchema) });
  spec.paths[canonical] = {
    get: operation("List your saved locations and location settings", "listCuserLocations", {
      200: response(ref("CurrentUserLocations"), {
        locations: [{ ...location, is_default: true }], defaultLocation: effective,
        defaultLocationId: exampleId, defaultTransportation: "CAR", globalPrivacy: "APPROXIMATE",
        privateRoutingEnabled: false, version: location.updated_at, supportedTransportation: ["CAR"],
        locationOnboardingCompleted: true,
        location_visibility: "APPROXIMATE", automatic_meetup_location_usage_enabled: false,
        location_usage_consent_at: null, consent_policy_version: null,
        required_consent_policy_version: "smart-meetup-location-v1", updated_at: location.updated_at,
        setup_status: "CONSENT_REQUIRED",
      }),
      ...missing,
    }, { description: `Includes the preferences found at ${canonicalExample}.` }),
    post: operation("Save a personal location", "createCuserLocation", {
      201: response(ref("SavedLocation"), { ...location, is_default: true }, "Created"),
      ...invalid, ...missing, ...conflict,
    }, { requestBody: body(canonicalCreate, { name: "Home", type: "HOME", latitude: 30, longitude: 31, setAsDefault: true }) }),
  };
  spec.paths[`${canonical}/default`] = {
    put: operation("Select your default starting location", "setCuserDefaultLocation", {
      200: response(selection, { defaultLocationId: exampleId, defaultLocation: effective }),
      ...invalid, ...missing, ...conflict,
    }, { requestBody: body(object({ locationId: uuid }), { locationId: exampleId }) }),
  };
  spec.paths[`${canonical}/{locationId}`] = {
    get: operation("Read your saved location", "getCuserLocation", {
      200: saved, ...invalid, ...missing,
    }, { parameters: canonicalParams }),
    patch: operation("Edit your saved location", "updateCuserLocation", {
      200: saved, ...invalid, ...missing, ...conflict,
    }, { parameters: canonicalParams, requestBody: body(canonicalUpdate, { name: "New name" }) }),
    delete: operation("Delete your saved location", "deleteCuserLocation", {
      200: response(selection, { defaultLocationId: null, defaultLocation: null }), ...invalid, ...missing,
    }, { parameters: canonicalParams, description: "Deleting the default selects the oldest remaining location, then the lowest UUID if creation times match." }),
  };
  spec.paths[`${root}/saved-locations`] = {
    get: operation("List your saved locations", "listSavedLocations", {
      200: response({ type: "array", items: ref("SavedLocation") }, [location]),
    }),
    post: operation("Create a saved location", "createSavedLocation", {
      201: { ...saved, description: "Created" }, ...invalid, ...missing, ...conflict,
    }, { requestBody: body(ref("CreateSavedLocation"), createExample) }),
  };
  spec.paths[`${root}/saved-locations/{id}`] = {
    get: operation("Get your saved location", "getSavedLocation", { 200: saved, ...invalid, ...missing }, { parameters: params }),
    patch: operation("Update your saved location", "updateSavedLocation", {
      200: saved, ...invalid, ...missing, ...conflict,
    }, { parameters: params, requestBody: body(ref("UpdateSavedLocation"), { name: "New name" }) }),
    delete: operation("Delete your saved location", "deleteSavedLocation", {
      200: cleared, ...invalid, ...missing,
    }, { parameters: params }),
  };
  spec.paths[`${root}/default-starting-location`] = {
    get: operation("Get your effective default starting location", "getDefaultStartingLocation", {
      200: response(nullable(effectiveSchema), effective, "The selected location, or null when setup is required"),
    }),
    put: operation("Set your default starting location", "setDefaultStartingLocation", {
      200: response(ref("EffectiveStartingLocation"), effective), ...invalid, ...missing, ...conflict,
    }, {
      description: "Select a personal saved location. A bookmark selection returns 409.",
      requestBody: body(ref("StartingLocationSelection"), { source: "saved_location", referenceId: exampleId }),
    }),
    delete: operation("Clear your default starting location", "clearDefaultStartingLocation", {
      200: cleared, ...conflict,
    }),
  };
}
