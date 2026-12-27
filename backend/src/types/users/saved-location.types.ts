import type { SavedTransportationPreference, TransportationMode } from "./transportation.types.js";

export const savedLocationTypes = ["home", "work", "university", "gym", "parents_house", "custom"] as const;
export const startingLocationSources = ["saved_location", "saved_place"] as const;
export const savedLocationPrivacyModes = ["private", "approximate", "authorized_exact"] as const;

export type SavedLocationPrivacy = typeof savedLocationPrivacyModes[number];

export type SavedLocationGroupPermission = {
  group_id: string;
  privacy_mode: SavedLocationPrivacy;
};

export type SavedLocationInput = {
  name: string;
  location_type: typeof savedLocationTypes[number];
  latitude: number;
  longitude: number;
  approximate_area?: string | null;
  address?: string | null;
  place_id?: string | null;
  preferred_transportation_mode?: TransportationMode | null;
  privacy_mode?: SavedLocationPrivacy;
  group_permissions?: SavedLocationGroupPermission[];
};

export type SavedLocation = Required<Omit<SavedLocationInput, "group_permissions">> & {
  id: string;
  is_default: boolean;
  group_permissions: SavedLocationGroupPermission[];
  created_at: Date;
  updated_at: Date;
};

export type SavedLocationCreate = SavedLocationInput & { client_id?: string; first_location_only?: boolean; set_as_default?: boolean };
export type SavedLocationUpdate = Partial<SavedLocationInput> & {
  set_as_default?: boolean;
  client_edit_id?: string;
  base_updated_at?: string;
};

export type StartingLocationSelection = {
  source: typeof startingLocationSources[number];
  referenceId: string;
};

export type EffectiveStartingLocation = SavedTransportationPreference & {
  source: StartingLocationSelection["source"];
  reference_id: string;
  name: string;
  latitude: number;
  longitude: number;
  approximate_area: string | null;
  location_type: SavedLocationInput["location_type"];
  place_id: string | null;
  privacy_mode: SavedLocationPrivacy;
  is_default: true;
};
