import { Router } from "express";
import {
  CurrentUserLocationPreferencesController, LocationPrivacyController,
} from "../../controllers/users/location-privacy.controller.js";
import { validate } from "../../middleware/validate.middleware.js";
import {
  currentLocationPreferencesPatchSchema,
  currentLocationPrivacySchema,
  currentLocationTransportationSchema,
  currentPrivateRoutingSchema,
  grantLocationConsentSchema,
  locationExclusionParamsSchema,
  updateLocationVisibilitySchema,
} from "../../validators/users/location-privacy.validator.js";

const router = Router();
const controller = new LocationPrivacyController();
const preferences = new CurrentUserLocationPreferencesController();
const current = "/cuser/location-preferences";
router.get(current, preferences.get);
router.patch(current, validate({ body: currentLocationPreferencesPatchSchema }), preferences.update);
router.put(current + "/privacy", validate({ body: currentLocationPrivacySchema }), preferences.updateVisibility);
router.put(current + "/transportation", validate({ body: currentLocationTransportationSchema }), preferences.updateTransportation);
router.put(current + "/private-routing", validate({ body: currentPrivateRoutingSchema }), preferences.updatePrivateRouting);
const currentExclusions = current + "/private-routing/excluded-groups";
router.get(currentExclusions, controller.listExclusions);
router.put(currentExclusions + "/:groupId", validate({ params: locationExclusionParamsSchema }), controller.exclude);
router.delete(currentExclusions + "/:groupId", validate({ params: locationExclusionParamsSchema }), controller.include);
router.get("/cuser/group-location-privacy", preferences.listGroups);

const privacy = "/me/location-privacy";
const consent = "/me/location-consent";
const groups = consent + "/excluded-groups";
const exclusion = groups + "/:groupId";
const params = locationExclusionParamsSchema;

router.get(privacy, controller.get);
router.patch(privacy, validate({ body: updateLocationVisibilitySchema }), controller.update);
router.put(consent, validate({ body: grantLocationConsentSchema }), controller.grant);
router.delete(consent, controller.withdraw);
router.get(groups, controller.listExclusions);
router.put(exclusion, validate({ params }), controller.exclude);
router.delete(exclusion, validate({ params }), controller.include);

export default router;
