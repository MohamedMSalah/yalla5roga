import type { Prisma, transportation_mode } from "@prisma/client";
import type { LocationPrivacy } from "../../repositories/users/location-privacy.repository.js";
import { StartingLocationOverrideRepository } from "../../repositories/users/starting-location-override.repository.js";
import { privateRoutingConsentVersion, startingLocationContextConsentVersion, type StartingLocationContext, type StartingLocationOverride } from "../../types/users/starting-location-override.js";
import type { SavedLocationPrivacy } from "../../types/users/saved-location.types.js";
import { EffectiveTransportationResolver } from "./effective-transportation-resolver.js";
import { LocationPrivacyPolicy } from "./location-privacy-policy.js";

type Owner = {
  userId: string;
  groupId?: string | null;
  privacy: LocationPrivacy | null;
  excluded: boolean;
  accountMode?: transportation_mode | null;
  groupVisibility?: "exact" | "approximate" | "hidden" | null;
};

type Personal = NonNullable<Awaited<ReturnType<StartingLocationOverrideRepository["personal"]>>>;
type Bookmark = NonNullable<Awaited<ReturnType<StartingLocationOverrideRepository["bookmark"]>>>;

export class ContextStartingLocationResolver {
  constructor(
    private readonly repository = new StartingLocationOverrideRepository(),
    private readonly privacy = new LocationPrivacyPolicy(),
    private readonly transportation = new EffectiveTransportationResolver(),
  ) {}

  private referenced(personal: Personal | null, bookmark: Bookmark | null) {
    const catalog = bookmark?.places;
    if (catalog && !catalog.discoverable) return null;
    const point = this.privacy.startingPoint({ saved_location: personal, saved_place: bookmark });
    const reference = personal ?? catalog;
    if (!point || !reference) return null;
    const place = personal?.place ?? catalog;
    const district = place?.discoverable &&
      point.latitude === place.latitude && point.longitude === place.longitude ? place.district : null;
    const bookmarkPlace = bookmark?.places;
    const districtForBookmark = bookmarkPlace?.discoverable ? bookmarkPlace.district : district;
    return {
      point,
      district: personal ? district : districtForBookmark,
      name: reference.name,
      name_ar: catalog?.name_ar ?? null,
      mode: personal?.preferred_transportation_mode ?? bookmark?.preferred_transportation_mode ?? null,
      privacyMode: (personal?.privacy_mode ?? "approximate") as SavedLocationPrivacy,
      locationId: personal?.id ?? null,
    };
  }

  private temporary(override: StartingLocationOverride & { personal_location: Personal | null; saved_place: Bookmark | null }) {
    if (override.location_source === "MANUAL_POINT") {
      const point = this.privacy.startingPoint({ saved_location: override, saved_place: null });
      return point && { point, name: null, name_ar: null, district: null, mode: null, privacyMode: "approximate" as SavedLocationPrivacy, locationId: null };
    }
    return this.referenced(override.personal_location, override.saved_place);
  }

  async resolveMany(tx: Prisma.TransactionClient, context: StartingLocationContext, owners: Owner[],
    now: Date, outingId?: string | null, locationOnly = false) {
    const eligible = owners.filter(owner => !owner.excluded);
    const ids = eligible.map(owner => owner.userId);
    const [sessionOverrides, outingOverrides] = await Promise.all([
      this.repository.list(tx, context, ids, now),
      context.kind === "meetup" && outingId ? this.repository.list(tx, { kind: "outing", id: outingId }, ids, now) : [],
    ]);
    const bySessionOwner = new Map(sessionOverrides.map(row => [row.user_id, row]));
    const byOutingOwner = new Map(outingOverrides.map(row => [row.user_id, row]));
    const originOverride = (owner: Owner) => {
      const session = bySessionOwner.get(owner.userId);
      return session?.consent_policy_version ? session : byOutingOwner.get(owner.userId);
    };
    const defaultAuthorized = new Set(eligible.filter(owner => {
      const override = originOverride(owner);
      return (context.kind === "meetup" && this.privacy.hasValidConsent(owner.privacy)) ||
        (override?.location_source === "DEFAULT" && override.consent_policy_version !== null);
    }).map(owner => owner.userId));
    const defaults = await this.repository.defaults(tx, [...defaultAuthorized]);
    const byDefaultOwner = new Map(defaults.map(row => [row.user_id, row]));
    const groupId = owners[0]?.groupId;
    // A saved location can be used as the default or as a temporary personal
    // starting point; both must honor the same per-group permission rows.
    const permissionUserIds = owners.map(owner => owner.userId);
    const permissionLocationIds = [
      ...defaults.flatMap(row => row.saved_location?.id ? [row.saved_location.id] : []),
      ...[...sessionOverrides, ...outingOverrides].flatMap(row =>
        row.personal_location?.id ? [row.personal_location.id] : []),
    ];
    const permissionRows = groupId && permissionLocationIds.length
      ? await this.repository.groupPermissions(tx, permissionUserIds, groupId, permissionLocationIds)
      : [];
    const byGroupPermission = new Map(
      permissionRows.map(row => [`${row.user_id}:${row.saved_location_id}`, row.privacy_mode]),
    );
    return new Map(owners.map(owner => {
      const primary = bySessionOwner.get(owner.userId);
      const override = originOverride(owner);
      const selection = byDefaultOwner.get(owner.userId);
      const temporary = override && this.temporary(override);
      const location = temporary || (selection && this.referenced(selection.saved_location, selection.saved_place)) || null;
      const transportation = locationOnly ? { mode: null, source: "unspecified" as const } : this.transportation.resolvePreferences(
        primary?.transportation_mode ?? override?.transportation_mode,
        location?.mode,
        owner.accountMode ?? null,
      );
      const status = location ? "READY" : owner.excluded ? "GROUP_EXCLUDED" :
        defaultAuthorized.has(owner.userId) ? "STARTING_LOCATION_REQUIRED" : "CONSENT_REQUIRED";
      const locationPrivacy = this.effectivePrivacy(
        location?.privacyMode ?? "approximate",
        location?.locationId ? byGroupPermission.get(`${owner.userId}:${location.locationId}`) : undefined,
      );
      const visibility = this.privacy.effectiveVisibility(owner.privacy?.location_visibility,
        owner.groupVisibility, locationPrivacy);
      const automatic = context.kind === "meetup" && this.privacy.hasValidConsent(owner.privacy) &&
        locationPrivacy !== "private";
      const routingAuthorized = Boolean(!owner.excluded && location && (override?.consent_policy_version
        ? override.consent_policy_version === privateRoutingConsentVersion &&
          (override.location_source === "DEFAULT" || temporary)
        : automatic));
      const locationAuthorized = routingAuthorized || Boolean(!owner.excluded && location &&
        override?.consent_policy_version === startingLocationContextConsentVersion &&
        (override.location_source === "DEFAULT" || temporary));
      const sharedArea = !locationAuthorized || visibility === "HIDDEN"
        ? { status: "HIDDEN" as const, district: null }
        : this.privacy.sharedArea(null, location?.district ?? null);
      const district = temporary ? null : sharedArea.district;
      return [owner.userId, {
        status, location, transportation, routingAuthorized, locationAuthorized, override: primary ?? override ?? null, temporary: Boolean(temporary),
        district, visibility,
        visiblePoint: locationAuthorized ? this.privacy.visiblePoint(visibility, location?.point ?? null) : null,
        dependency: [!temporary && this.privacy.hasValidConsent(owner.privacy) ? owner.privacy.location_usage_consent_at : null, owner.excluded,
          override?.id, override?.expires_at, override?.consent_policy_version,
          ...(!locationOnly ? [override?.updated_at, primary?.id, primary?.updated_at] : []),
          temporary ? null : selection?.saved_location_id, temporary ? null : selection?.saved_place_id,
          location?.point, locationOnly ? locationAuthorized : routingAuthorized, district, visibility, locationPrivacy,
          ...(!locationOnly && location ? [transportation] : [])],
      }] as const;
    }));
  }

  /**
   * Fail closed: `authorized_exact` only grants exact handling to groups with
   * an explicit permission row. Every other group sees the approximate area.
   */
  private effectivePrivacy(
    base: SavedLocationPrivacy,
    permission: SavedLocationPrivacy | undefined,
  ): SavedLocationPrivacy {
    if (base === "private" || permission === "private") return "private";
    if (base !== "authorized_exact") return "approximate";
    return permission === "authorized_exact" ? "authorized_exact" : "approximate";
  }
}
