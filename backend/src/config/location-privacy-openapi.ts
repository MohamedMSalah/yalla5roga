import {
  locationSetupStatuses,
  locationUsagePolicyVersion,
  locationVisibilityValues,
} from "../types/users/location-privacy.types.js";
import { transportationModes } from "../types/users/transportation.types.js";

type Schema = Record<string, unknown>;

export function extendLocationPrivacyOpenApi(spec: {
  paths: Record<string, Record<string, Schema>>;
  components: { schemas: Record<string, Schema> };
}) {
  const privacy = "/api/users/me/location-privacy";
  const consent = "/api/users/me/location-consent";
  const exclusions = consent + "/excluded-groups";
  const shared = "/api/groups/{groupId}/members/{userId}/starting-location-area";
  const uuid = { type: "string", format: "uuid" };
  const date = { type: "string", format: "date-time" };
  const visibility = { type: "string", enum: locationVisibilityValues, default: "APPROXIMATE" };
  const version = { type: "string", minLength: 1, maxLength: 64, example: locationUsagePolicyVersion };
  const flag = { type: "boolean" };
  const group = { name: "groupId", in: "path", required: true, schema: uuid };
  const object = (properties: Record<string, Schema>, required = Object.keys(properties)) => ({
    type: "object", properties, required, additionalProperties: false,
  });
  const ref = (name: string) => ({ $ref: `#/components/schemas/${name}` });
  const error = (name: string) => ({ $ref: `#/components/responses/${name}` });
  const body = (schema: Schema) => ({ required: true, content: { "application/json": { schema } } });
  const success = (data: Schema) => ({
    description: "Success. Private response with Cache-Control: private, no-store.",
    content: { "application/json": { schema: object({ success: flag, data }) } },
  });
  const operation = (
    operationId: string, summary: string, data: Schema, errors: Schema,
    details: Schema = {},
  ) => ({
    tags: ["Users"], operationId, summary, security: [{ bearerAuth: [] }], ...details,
    responses: { 200: success(data), 401: error("Unauthorized"), 500: error("InternalServerError"), ...errors },
  });
  const ownerErrors = { 404: error("NotFound") };
  const validation = { 400: error("BadRequest") };
  const groupErrors = { ...ownerErrors, ...validation, 403: error("Forbidden") };
  const privacySettings = {
    location_visibility: visibility,
    automatic_meetup_location_usage_enabled: { ...flag, default: false, description: "True only for valid current consent." },
    location_usage_consent_at: { ...date, nullable: true },
    consent_policy_version: { ...version, nullable: true },
    required_consent_policy_version: version,
    updated_at: date,
    setup_status: { type: "string", enum: locationSetupStatuses },
  };
  Object.assign(spec.components.schemas, {
    LocationPrivacySettings: object(privacySettings),
    GroupLocationExclusion: object({ group_id: uuid, created_at: date }),
    SharedStartingLocationArea: {
      oneOf: [
        object({ status: { type: "string", enum: ["APPROXIMATE"] }, district: { type: "string" } }),
        object({ status: { type: "string", enum: ["HIDDEN", "UNAVAILABLE"] }, district: { type: "string", nullable: true, enum: [null] } }),
      ],
    },
  });
  const settings = ref("LocationPrivacySettings");
  const transportation = { type: "string", enum: transportationModes };
  const preferencePath = "/api/users/cuser/location-preferences";
  const groupPath = "/api/groups/{groupId}/cuser/location-privacy";
  const preferenceSettings = {
    ...privacySettings,
    defaultLocationId: { ...uuid, nullable: true },
    defaultLocation: { ...spec.components.schemas.EffectiveStartingLocation, nullable: true },
    defaultTransportation: { ...transportation, default: "CAR" },
    supportedTransportation: { type: "array", items: transportation },
    globalPrivacy: visibility,
    privateRoutingEnabled: flag,
    locationOnboardingCompleted: flag,
    version: date,
  };
  const groupPrivacy = {
    groupId: uuid, globalPrivacy: visibility,
    overridePrivacy: { ...visibility, nullable: true, enum: [...locationVisibilityValues, null] },
    effectivePrivacy: visibility, isInherited: flag,
  };
  Object.assign(spec.components.schemas, {
    CurrentUserLocationPreferences: object(preferenceSettings),
    CurrentUserLocations: object({ ...preferenceSettings, locations: { type: "array", items: ref("SavedLocation") } }),
    CurrentUserGroupLocationPrivacy: object(groupPrivacy),
    CurrentUserGroupLocationPrivacyList: object({
      globalPrivacy: visibility,
      groups: { type: "array", items: object({
        ...groupPrivacy, groupName: { type: "string" }, groupImageUrl: { type: "string", nullable: true },
      }) },
    }),
  });
  const preferences = ref("CurrentUserLocationPreferences");
  const groupPreference = ref("CurrentUserGroupLocationPrivacy");
  const visibilityBody = object({ privacy: visibility, expectedPrivacy: visibility }, ["privacy"]);
  const transportationBody = object({ transportation, expectedTransportation: transportation }, ["transportation"]);
  const preferenceErrors = { ...ownerErrors, ...validation, 409: error("Conflict") };
  const groupWriteErrors = { ...groupErrors, 409: error("Conflict") };
  const preferenceChanges = {
    ...object({
      privacy: visibility, expectedPrivacy: visibility, transportation, expectedTransportation: transportation,
      privateRoutingEnabled: flag, consentPolicyVersion: version,
    }, []),
    anyOf: [{ required: ["privacy"] }, { required: ["transportation"] }, { required: ["privateRoutingEnabled"] }],
  };
  spec.paths[preferencePath] = {
    get: operation("getCuserLocationPreferences", "Read your location preferences", preferences, ownerErrors),
    patch: operation("patchCuserLocationPreferences", "Update your location preferences atomically",
      preferences, preferenceErrors, { requestBody: body(preferenceChanges) }),
  };
  spec.paths[preferencePath + "/privacy"] = {
    put: operation("setCuserLocationPrivacy", "Set your default location visibility", preferences, preferenceErrors,
      { requestBody: body(visibilityBody), description: "Existing group visibility overrides are preserved." }),
  };
  spec.paths[preferencePath + "/transportation"] = {
    put: operation("setCuserTransportation", "Set your default transportation", preferences, preferenceErrors,
      { requestBody: body(transportationBody), description: "The requested mode must support Smart Meetup matrices." }),
  };
  spec.paths[preferencePath + "/private-routing"] = {
    put: operation("setCuserPrivateRouting", "Change your Smart Meetup private routing authorization", preferences, preferenceErrors,
      { requestBody: body(object({ enabled: flag, consentPolicyVersion: version }, ["enabled"])),
        description: "Send the current consent policy version when enabling. Withdrawing consent does not change location visibility." }),
  };
  spec.paths["/api/users/cuser/group-location-privacy"] = {
    get: operation("listCuserGroupLocationPrivacy", "List your active groups and their effective location privacy",
      ref("CurrentUserGroupLocationPrivacyList"), ownerErrors),
  };
  spec.paths[groupPath] = {
    get: operation("getCuserGroupLocationPrivacy", "Read your own visibility in this group",
      groupPreference, groupErrors, { parameters: [group] }),
    put: operation("setCuserGroupLocationPrivacy", "Set your own visibility in this group",
      groupPreference, groupWriteErrors, { parameters: [group], requestBody: body(visibilityBody) }),
    delete: operation("resetCuserGroupLocationPrivacy", "Inherit your default privacy in this group",
      groupPreference, groupErrors, { parameters: [group] }),
  };
  const exclusionChange = object({ group_id: uuid, excluded: flag });
  const currentExclusions = preferencePath + "/private-routing/excluded-groups";
  spec.paths[currentExclusions] = {
    get: operation("listCuserPrivateRoutingExclusions", "List your current group private-routing exclusions",
      { type: "array", items: ref("GroupLocationExclusion") }, {}),
  };
  spec.paths[currentExclusions + "/{groupId}"] = {
    put: operation("excludeCuserGroupFromPrivateRouting", "Exclude your location from group calculation",
      exclusionChange, groupErrors, { parameters: [group] }),
    delete: operation("removeCuserPrivateRoutingExclusion", "Remove your group private-routing exclusion",
      exclusionChange, groupErrors, { parameters: [group] }),
  };
  spec.paths[privacy] = {
    get: operation("getLocationPrivacy", "Read your location privacy and setup state", settings, ownerErrors),
    patch: operation("updateLocationVisibility", "Update how current group members see your starting area", settings,
      { ...ownerErrors, ...validation }, {
        requestBody: body(object({ location_visibility: visibility })),
        description: "Visibility and automatic calculation permission are independent.",
      }),
  };
  spec.paths[consent] = {
    put: operation("grantLocationUsageConsent", "Explicitly grant current Smart Meetup location consent", settings,
      { ...ownerErrors, ...validation, 409: error("Conflict") }, {
        requestBody: body(object({ consent_policy_version: version })),
        description: "Call only after the signed-in owner confirms the current policy for internal calculations.",
      }),
    delete: operation("withdrawLocationUsageConsent", "Withdraw Smart Meetup location consent", settings, ownerErrors),
  };
  spec.paths[exclusions] = {
    get: operation("listGroupLocationExclusions", "List your exclusions for groups you still belong to",
      { type: "array", items: ref("GroupLocationExclusion") }, {}),
  };
  spec.paths[exclusions + "/{groupId}"] = {
    put: operation("excludeGroupFromLocationUsage", "Exclude one of your current groups from automatic calculation",
      exclusionChange, groupErrors, { parameters: [group] }),
    delete: operation("removeGroupLocationExclusion", "Remove your exclusion for a current group",
      exclusionChange, groupErrors, { parameters: [group] }),
  };
  spec.paths[shared] = {
    get: operation("getSharedStartingLocationArea", "Read a current group member's shared starting area",
      ref("SharedStartingLocationArea"), groupErrors, {
        tags: ["Group Members"],
        parameters: [group, { name: "userId", in: "path", required: true, schema: { type: "string", maxLength: 128 } }],
        description: "Both accounts must be current group members. The response contains only a status and an optional verified district.",
      }),
  };
}
