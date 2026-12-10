import type { LocationPrivacy } from "../../repositories/users/location-privacy.repository.js";
import {
  locationUsagePolicyVersion,
  type LocationVisibility,
  type SharedStartingArea,
  type StartingPoint,
} from "../../types/users/location-privacy.types.js";
import type { SavedLocationPrivacy } from "../../types/users/saved-location.types.js";

type Privacy = LocationPrivacy | null;
type Coordinates = { latitude: number | null; longitude: number | null };

export class LocationPrivacyPolicy {
  hasValidConsent(privacy: Privacy): privacy is LocationPrivacy {
    return privacy !== null &&
      privacy.automatic_meetup_location_usage_enabled &&
      privacy.consent_policy_version === locationUsagePolicyVersion &&
      privacy.location_usage_consent_at !== null &&
      privacy.location_usage_consent_at.getTime() <= Date.now();
  }

  isHidden(privacy: Privacy) {
    return privacy?.location_visibility === "HIDDEN";
  }

  effectiveVisibility(
    global: LocationVisibility | undefined,
    group: "exact" | "approximate" | "hidden" | null | undefined,
    restriction: SavedLocationPrivacy,
  ): LocationVisibility {
    const requested = group === "exact" ? "EXACT" : group === "hidden" ? "HIDDEN" :
      group === "approximate" ? "APPROXIMATE" : global ?? "APPROXIMATE";
    if (requested === "HIDDEN" || restriction === "private") return "HIDDEN";
    return requested === "EXACT" && restriction === "authorized_exact" ? "EXACT" : "APPROXIMATE";
  }

  visiblePoint(visibility: LocationVisibility, point: StartingPoint | null) {
    if (visibility === "HIDDEN" || point === null) return null;
    if (visibility === "EXACT") return { ...point, accuracy_meters: null };
    // Stable 0.05-degree cells prevent repeated reads from narrowing the origin.
    const center = (value: number, limit: number) =>
      (Math.min(limit * 20 - 1, Math.floor(value * 20)) + 0.5) / 20;
    return { latitude: center(point.latitude, 90), longitude: center(point.longitude, 180), accuracy_meters: 4000 };
  }

  startingPoint(selection: {
    saved_location: Coordinates | null;
    saved_place: { places: Coordinates } | null;
  } | null): StartingPoint | null {
    const point = selection?.saved_location ?? selection?.saved_place?.places;
    const { latitude, longitude } = point ?? {};
    if (typeof latitude !== "number" || !Number.isFinite(latitude) || Math.abs(latitude) > 90 ||
        typeof longitude !== "number" || !Number.isFinite(longitude) || Math.abs(longitude) > 180) {
      return null;
    }
    return { latitude, longitude };
  }

  sharedArea(privacy: Privacy, catalogDistrict: string | null): SharedStartingArea {
    if (this.isHidden(privacy)) return { status: "HIDDEN", district: null };
    const district = catalogDistrict?.trim();
    // Fail closed on location-like free text, street labels, numbers or punctuation.
    if (!district || !/^[\p{L}\p{M}]+(?:[ -][\p{L}\p{M}]+)*$/u.test(district) ||
        /(?:^|[ -])(?:street|st|road|rd|avenue|ave|lane|ln|building|floor|apartment|شارع|طريق|عمارة|شقة|ميدان)(?:$|[ -])/iu.test(district)) {
      return { status: "UNAVAILABLE", district: null };
    }
    return { status: "APPROXIMATE", district };
  }
}
