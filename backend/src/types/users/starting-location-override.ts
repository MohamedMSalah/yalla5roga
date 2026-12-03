
import type { starting_location_overrides, transportation_mode } from "@prisma/client";

export const overrideSource = {
  DEFAULT: "default_location",
  PERSONAL_LOCATION: "personal_location",
  SAVED_PLACE: "saved_place",
  MANUAL_POINT: "manual_point",
} as const;

export type StartingLocationOverride = Omit<starting_location_overrides, "source_type" | "saved_location_id" | "transport_mode"> & {
  location_source: keyof typeof overrideSource;
  personal_location_id: string | null;
  transportation_mode: transportation_mode | null;
};

// Context-only use does not extend the account's automatic Smart Meetup policy.
export const startingLocationContextConsentVersion = "starting-location-context-v1";

export const privateRoutingConsentVersion = "private-routing-v1";

export type StartingLocationContext =
  | { kind: "meetup"; id: string }
  | { kind: "outing"; id: string };

export type StartingLocationOverrideInput = {
  routing_consent_policy_version?: string;
  transportation_mode?: transportation_mode | null;
} & (
  | { location_source: "DEFAULT"; consent_policy_version?: string }
  | { location_source: "PERSONAL_LOCATION"; personal_location_id: string; consent_policy_version: string }
  | { location_source: "SAVED_PLACE"; saved_place_id: string; consent_policy_version: string }
  | { location_source: "MANUAL_POINT"; latitude: number; longitude: number; consent_policy_version: string }
);
