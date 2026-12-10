import type { Request } from "express";
import {
  CurrentUserGroupLocationPrivacyUseCase,
  CurrentUserLocationPreferencesUseCase,
  GetLocationPrivacyUseCase,
  GrantLocationUsageConsentUseCase,
  ListGroupLocationExclusionsUseCase,
  SetGroupLocationExclusionUseCase,
  UpdateLocationVisibilityUseCase,
  WithdrawLocationUsageConsentUseCase,
} from "../../usecases/users/location-privacy.usecases.js";
import { ownerLocationMutation, ownerResponse } from "./saved-location.controller.js";

export class LocationPrivacyController {
  constructor(
    read = new GetLocationPrivacyUseCase(),
    update = new UpdateLocationVisibilityUseCase(),
    grant = new GrantLocationUsageConsentUseCase(),
    withdraw = new WithdrawLocationUsageConsentUseCase(),
    exclusions = new ListGroupLocationExclusionsUseCase(),
    setExclusion = new SetGroupLocationExclusionUseCase(),
  ) {
    this.get = ownerResponse((uid) => read.execute(uid));
    this.update = ownerLocationMutation((uid, req) => update.execute(uid, req.body.location_visibility));
    this.grant = ownerLocationMutation((uid, req) => grant.execute(uid, req.body.consent_policy_version));
    this.withdraw = ownerLocationMutation((uid) => withdraw.execute(uid));
    this.listExclusions = ownerResponse((uid) => exclusions.execute(uid));
    this.exclude = ownerLocationMutation((uid, req) => setExclusion.execute(uid, req.params.groupId as string, true));
    this.include = ownerLocationMutation((uid, req) => setExclusion.execute(uid, req.params.groupId as string, false));
  }

  readonly get;
  readonly update;
  readonly grant;
  readonly withdraw;
  readonly listExclusions;
  readonly exclude;
  readonly include;
}

export class CurrentUserLocationPreferencesController {
  constructor(
    preferences = new CurrentUserLocationPreferencesUseCase(),
    groupPrivacy = new CurrentUserGroupLocationPrivacyUseCase(),
  ) {
    this.locations = ownerResponse(uid => preferences.execute(uid, true));
    this.get = ownerResponse(uid => preferences.execute(uid));
    this.update = ownerLocationMutation((uid, req) => preferences.update(uid, req.body));
    this.updateVisibility = this.update;
    this.updateTransportation = this.update;
    this.updatePrivateRouting = ownerLocationMutation((uid, req) => preferences.update(uid, {
      privateRoutingEnabled: req.body.enabled, consentPolicyVersion: req.body.consentPolicyVersion,
    }));
    this.listGroups = ownerResponse(uid => groupPrivacy.list(uid));
    const groupId = (req: Request) => req.params.groupId as string;
    this.getGroup = ownerResponse((uid, req) => groupPrivacy.execute(uid, groupId(req)));
    this.updateGroup = ownerLocationMutation((uid, req) =>
      groupPrivacy.execute(uid, groupId(req), req.body.privacy, req.body.expectedPrivacy));
    this.clearGroup = ownerLocationMutation((uid, req) => groupPrivacy.execute(uid, groupId(req), null));
  }

  readonly locations;
  readonly get;
  readonly update;
  readonly updateVisibility;
  readonly updateTransportation;
  readonly updatePrivateRouting;
  readonly listGroups;
  readonly getGroup;
  readonly updateGroup;
  readonly clearGroup;
}
