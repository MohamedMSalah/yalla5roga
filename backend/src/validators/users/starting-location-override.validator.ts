
import { z } from "zod";

const consent = z.string().min(1).max(64);
const temporary = {
  consent_policy_version: consent,
  routing_consent_policy_version: consent.optional(),
};

export const startingLocationOverrideBody = z.discriminatedUnion("location_source", [
  z.strictObject({ location_source: z.literal("DEFAULT"),
    consent_policy_version: consent.optional(),
    routing_consent_policy_version: consent.optional(),
  }).refine(input => input.consent_policy_version !== undefined ||
    input.routing_consent_policy_version !== undefined,
    "Authorize the default point"),
  z.strictObject({ location_source: z.literal("PERSONAL_LOCATION"), personal_location_id: z.uuid(), ...temporary }),
  z.strictObject({ location_source: z.literal("SAVED_PLACE"), saved_place_id: z.uuid(), ...temporary }),
  z.strictObject({ location_source: z.literal("MANUAL_POINT"), latitude: z.number().min(-90).max(90),
    longitude: z.number().min(-180).max(180), ...temporary }),
]);
