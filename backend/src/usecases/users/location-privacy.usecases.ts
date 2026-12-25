import { randomUUID } from "node:crypto";
import type { Prisma } from "@prisma/client";
import { LocationPrivacyRepository, type LocationPrivacy, visibilityFromStorage } from "../../repositories/users/location-privacy.repository.js";
import { SavedLocationRepository } from "../../repositories/users/saved-location.repository.js";
import { configuredRoutingCapabilities } from "../../services/routing/valhalla-route-preview.service.js";
import { LocationPrivacyPolicy } from "../../services/users/location-privacy-policy.js";
import { LocationUsageAuthorizationService } from "../../services/users/location-usage-authorization.service.js";
import {
  locationUsagePolicyVersion,
  type LocationVisibility,
} from "../../types/users/location-privacy.types.js";
import { ConflictError, ForbiddenError, NotFoundError } from "../../utils/errors.js";
import type { TransportationMode } from "../../types/users/transportation.types.js";
import type { EffectiveStartingLocation } from "../../types/users/saved-location.types.js";

const defaultVisibility: LocationVisibility = "APPROXIMATE";

type PreferencesPatch = {
  privacy?: LocationVisibility;
  expectedPrivacy?: LocationVisibility;
  transportation?: TransportationMode;
  expectedTransportation?: TransportationMode;
  privateRoutingEnabled?: boolean;
  consentPolicyVersion?: string;
};

class LocationPrivacyUseCase {
  constructor(
    protected readonly repository = new LocationPrivacyRepository(),
    protected readonly policy = new LocationPrivacyPolicy(),
  ) {}

  protected async owner(tx: Prisma.TransactionClient, userId: string, edit = false) {
    const [owner] = await this.repository.lockUsers(tx, [userId], edit);
    if (!owner) throw new NotFoundError("User");
    return owner;
  }

  protected async settings(tx: Prisma.TransactionClient, owner: { id: string; created_at: Date }) {
    const privacy = await this.repository.get(tx, owner.id);
    const startingPoint = this.policy.hasValidConsent(privacy)
      ? this.policy.startingPoint(await this.repository.getStartingPoint(tx, owner.id))
      : null;
    return this.settingsProjection(owner, privacy, Boolean(startingPoint));
  }

  protected settingsProjection(owner: { created_at: Date }, privacy: LocationPrivacy | null, hasPoint: boolean) {
    const enabled = this.policy.hasValidConsent(privacy);
    return {
      location_visibility: privacy?.location_visibility ?? defaultVisibility,
      automatic_meetup_location_usage_enabled: enabled,
      location_usage_consent_at: privacy?.location_usage_consent_at ?? null,
      consent_policy_version: privacy?.consent_policy_version ?? null,
      required_consent_policy_version: locationUsagePolicyVersion,
      updated_at: privacy?.updated_at ?? owner.created_at,
      setup_status: !enabled ? "CONSENT_REQUIRED" : hasPoint ? "READY" : "STARTING_LOCATION_REQUIRED",
    };
  }

  protected consentPatch(enabled: boolean, privacy: LocationPrivacy | null, version?: string) {
    if (enabled && version !== locationUsagePolicyVersion) {
      throw new ConflictError("Read and accept the current Smart Meetup location policy");
    }
    if (enabled ? this.policy.hasValidConsent(privacy) : !privacy?.automatic_meetup_location_usage_enabled) return {};
    return {
      automatic_meetup_location_usage_enabled: enabled,
      location_usage_consent_at: enabled ? new Date() : null,
      consent_policy_version: enabled ? locationUsagePolicyVersion : null,
      authorization_revision: randomUUID(),
    };
  }
}

export class GetLocationPrivacyUseCase extends LocationPrivacyUseCase {
  execute(userId: string) {
    return this.repository.transaction(async (tx) => this.settings(tx, await this.owner(tx, userId)));
  }
}

export class UpdateLocationVisibilityUseCase extends LocationPrivacyUseCase {
  execute(userId: string, visibility: LocationVisibility) {
    return this.repository.transaction(async (tx) => {
      const owner = await this.owner(tx, userId, true);
      const privacy = await this.repository.get(tx, userId);
      if ((privacy?.location_visibility ?? "APPROXIMATE") !== visibility) {
        await this.repository.set(tx, userId, { location_visibility: visibility });
      }
      return this.settings(tx, owner);
    });
  }
}

export class GrantLocationUsageConsentUseCase extends LocationPrivacyUseCase {
  execute(userId: string, acceptedPolicyVersion: string) {
    return this.repository.transaction(async (tx) => {
      const owner = await this.owner(tx, userId, true);
      const privacy = await this.repository.get(tx, userId);
      const patch = this.consentPatch(true, privacy, acceptedPolicyVersion);
      if (Object.keys(patch).length) await this.repository.set(tx, userId, patch);
      return this.settings(tx, owner);
    });
  }
}

export class WithdrawLocationUsageConsentUseCase extends LocationPrivacyUseCase {
  execute(userId: string) {
    return this.repository.transaction(async (tx) => {
      const owner = await this.owner(tx, userId, true);
      const privacy = await this.repository.get(tx, userId);
      await tx.starting_location_overrides.deleteMany({ where: { user_id: userId } });
      const patch = this.consentPatch(false, privacy);
      if (Object.keys(patch).length) await this.repository.set(tx, userId, patch);
      return this.settings(tx, owner);
    });
  }
}

export class ListGroupLocationExclusionsUseCase extends LocationPrivacyUseCase {
  execute(userId: string) {
    return this.repository.listExclusions(userId);
  }
}

export class SetGroupLocationExclusionUseCase extends LocationPrivacyUseCase {
  execute(userId: string, groupId: string, excluded: boolean) {
    return this.repository.transaction(async (tx) => {
      await this.owner(tx, userId, true);
      await this.repository.lockGroup(tx, groupId);
      if (!(await this.repository.lockMemberships(tx, groupId, [userId])).length) {
        throw new ForbiddenError("Current group membership required");
      }
      const existing = await this.repository.getExclusion(tx, userId, groupId);
      if (Boolean(existing) !== excluded) {
        await this.repository.changeExclusion(tx, userId, groupId, excluded);
        await this.repository.set(tx, userId, { authorization_revision: randomUUID() });
      }
      return { group_id: groupId, excluded };
    });
  }
}

export class ResolveAuthorizedStartingLocationUseCase {
  constructor(private readonly authorization = new LocationUsageAuthorizationService()) {}

  execute(groupId: string, requesterId: string, subjectId: string) {
    return this.authorization.resolveForCalculation(groupId, requesterId, [subjectId]);
  }
}

type PreferenceOwner = Awaited<ReturnType<LocationPrivacyUseCase["owner"]>>;

export class CurrentUserLocationPreferencesUseCase extends LocationPrivacyUseCase {
  constructor(
    private readonly savedLocations = new SavedLocationRepository(),
    private readonly capabilities = configuredRoutingCapabilities,
  ) { super(); }

  execute(userId: string, includeLocations = false) {
    return this.readOrUpdate(userId, undefined, includeLocations);
  }

  update(userId: string, patch: PreferencesPatch) {
    return this.readOrUpdate(userId, patch);
  }

  private async readOrUpdate(userId: string, patch?: PreferencesPatch, includeLocations = false) {
    const supportedTransportation = (await this.capabilities())
      .filter(mode => mode.supports_matrices && mode.can_store_preference)
      .map(mode => mode.mode);
    return this.repository.transaction(async tx => {
      let owner = await this.owner(tx, userId, Boolean(patch));
      let privacy = await this.repository.get(tx, userId);
      if (patch) {
        const currentPrivacy = privacy?.location_visibility ?? defaultVisibility;
        const currentTransportation = owner.default_transport_mode ?? "CAR";
        if (patch.privacy !== currentPrivacy && patch.expectedPrivacy !== undefined && patch.expectedPrivacy !== currentPrivacy) {
          throw new ConflictError("Location privacy changed on another device");
        }
        if (patch.transportation !== currentTransportation && patch.expectedTransportation !== undefined &&
          patch.expectedTransportation !== currentTransportation) {
          throw new ConflictError("Default transportation changed on another device");
        }
        if (patch.transportation && patch.transportation !== currentTransportation) {
          if (!supportedTransportation.includes(patch.transportation)) {
            throw new ConflictError("Transportation is unavailable for Smart Meetup", "TRANSPORTATION_UNAVAILABLE");
          }
          owner = await tx.users.update({
            where: { id: userId }, data: { default_transport_mode: patch.transportation },
            select: {
              id: true, created_at: true, updated_at: true, default_transport_mode: true, location_onboarding_completed: true,
            },
          });
        }
        const useConsent = patch.privateRoutingEnabled;
        const consent = useConsent === undefined ? {} : this.consentPatch(useConsent, privacy, patch.consentPolicyVersion);
        const visibility = patch.privacy && patch.privacy !== currentPrivacy ? { location_visibility: patch.privacy } : {};
        const changes = { ...consent, ...visibility };
        if (useConsent === false) {
          await tx.starting_location_overrides.deleteMany({ where: { user_id: userId } });
        }
        if (Object.keys(changes).length) {
          await this.repository.set(tx, userId, changes);
          privacy = await this.repository.get(tx, userId);
        }
      }
      const collection = includeLocations ? await this.savedLocations.listWithDefault(userId, tx) : null;
      const defaultLocation = collection ? collection.defaultLocation : await this.savedLocations.getDefault(userId, tx);
      const preferences = this.project(owner, privacy, defaultLocation);
      return {
        ...preferences, supportedTransportation,
        ...(collection && { locations: collection.locations }),
      };
    });
  }

  private project(owner: PreferenceOwner, privacy: LocationPrivacy | null, defaultLocation: EffectiveStartingLocation | null) {
    const settings = this.settingsProjection(owner, privacy, Boolean(defaultLocation));
    const version = new Date(Math.max(owner.updated_at.getTime(), settings.updated_at.getTime()));
    return {
      ...settings, version,
      defaultLocation,
      defaultLocationId: defaultLocation?.source === "saved_location" ? defaultLocation.reference_id : null,
      defaultTransportation: owner.default_transport_mode ?? "CAR",
      globalPrivacy: settings.location_visibility,
      privateRoutingEnabled: settings.automatic_meetup_location_usage_enabled,
      locationOnboardingCompleted: defaultLocation?.source === "saved_location",
    };
  }
}

function groupPrivacy(groupId: string, globalPrivacy: LocationVisibility, overridePrivacy: LocationVisibility | null) {
  return { groupId, globalPrivacy, overridePrivacy, effectivePrivacy: overridePrivacy ?? globalPrivacy, isInherited: overridePrivacy === null };
}

export class CurrentUserGroupLocationPrivacyUseCase extends LocationPrivacyUseCase {
  list(userId: string) {
    return this.repository.transaction(async (tx) => {
      await this.owner(tx, userId);
      const globalPrivacy = (await this.repository.get(tx, userId))?.location_visibility ?? defaultVisibility;
      const groups = (await this.repository.listGroupOverrides(tx, userId)).map(({ visibility, ...group }) => ({
        ...group,
        ...groupPrivacy(group.groupId, globalPrivacy, visibility ? visibilityFromStorage(visibility) : null),
      }));
      return { globalPrivacy, groups };
    });
  }

  execute(userId: string, groupId: string, visibility?: LocationVisibility | null, expectedPrivacy?: LocationVisibility) {
    return this.repository.transaction(async (tx) => {
      await this.owner(tx, userId, visibility !== undefined);
      await this.repository.lockGroup(tx, groupId);
      if (!(await this.repository.lockMemberships(tx, groupId, [userId])).length) {
        throw new ForbiddenError("Current group membership required");
      }
      const globalPrivacy = (await this.repository.get(tx, userId))?.location_visibility ?? defaultVisibility;
      const stored = (await this.repository.getGroupOverride(tx, userId, groupId))?.visibility_override;
      const current = stored ? visibilityFromStorage(stored) : null;
      if (visibility === undefined || visibility === current) return groupPrivacy(groupId, globalPrivacy, current);
      if (expectedPrivacy !== undefined && expectedPrivacy !== (current ?? globalPrivacy)) {
        throw new ConflictError("Group location privacy changed on another device");
      }
      await this.repository.setGroupVisibility(tx, userId, groupId, visibility);
      return groupPrivacy(groupId, globalPrivacy, visibility);
    });
  }
}
