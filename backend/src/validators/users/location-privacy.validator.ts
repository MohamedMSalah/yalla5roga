import { z } from "zod";
import { locationVisibilityValues } from "../../types/users/location-privacy.types.js";
import { transportationModes } from "../../types/users/transportation.types.js";

export const updateLocationVisibilitySchema = z.strictObject({
  location_visibility: z.enum(locationVisibilityValues),
});

export const grantLocationConsentSchema = z.strictObject({
  consent_policy_version: z.string().trim().min(1).max(64),
});

export const locationExclusionParamsSchema = z.object({ groupId: z.uuid().transform(id => id.toLowerCase()) });

export const sharedStartingAreaParamsSchema = locationExclusionParamsSchema.extend({
  userId: z.string().min(1).max(128),
});

const visibility = z.enum(locationVisibilityValues);
const transportation = z.enum(transportationModes);
const consentVersion = z.string().trim().min(1).max(64);
export const currentLocationPrivacySchema = z.strictObject({
  privacy: visibility, expectedPrivacy: visibility.optional(),
});
export const currentLocationTransportationSchema = z.strictObject({
  transportation, expectedTransportation: transportation.optional(),
});
export const currentPrivateRoutingSchema = z.strictObject({
  enabled: z.boolean(), consentPolicyVersion: consentVersion.optional(),
});
export const currentLocationPreferencesPatchSchema = z.strictObject({
  privacy: visibility.optional(),
  expectedPrivacy: visibility.optional(),
  transportation: transportation.optional(),
  expectedTransportation: transportation.optional(),
  privateRoutingEnabled: z.boolean().optional(),
  consentPolicyVersion: consentVersion.optional(),
}).refine(data => data.privacy !== undefined || data.transportation !== undefined || data.privateRoutingEnabled !== undefined,
  "Provide a preference to update")
  .refine(data => data.expectedPrivacy === undefined || data.privacy !== undefined, "Provide the new privacy preference")
  .refine(data => data.expectedTransportation === undefined || data.transportation !== undefined,
    "Provide the new transportation preference");
