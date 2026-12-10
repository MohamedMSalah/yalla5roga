import { Router } from "express";
import { SavedLocationController } from "../../controllers/users/saved-location.controller.js";
import { CurrentUserLocationPreferencesController } from "../../controllers/users/location-privacy.controller.js";
import { validate } from "../../middleware/validate.middleware.js";
import {
  currentUserCreateLocationSchema,
  currentUserDefaultLocationSchema,
  currentUserLocationIdParamsSchema,
  currentUserUpdateLocationSchema,
  savedLocationBodySchema,
  savedLocationIdParamsSchema,
  startingLocationSelectionSchema,
  updateSavedLocationBodySchema,
} from "../../validators/users/saved-location.validator.js";

const router = Router();
const controller = new SavedLocationController();
const preferences = new CurrentUserLocationPreferencesController();
const canonical = "/cuser/locations";
const canonicalItem = canonical + "/:locationId";
const canonicalParams = currentUserLocationIdParamsSchema;
router.get(canonical, preferences.locations);
router.post(canonical, validate({ body: currentUserCreateLocationSchema }), controller.create);
router.put(canonical + "/default", validate({ body: currentUserDefaultLocationSchema }), controller.setPersonalDefault);
router.get(canonicalItem, validate({ params: canonicalParams }), controller.get);
router.patch(canonicalItem, validate({ params: canonicalParams, body: currentUserUpdateLocationSchema }), controller.update);
router.delete(canonicalItem, validate({ params: canonicalParams }), controller.deleteWithDefault);

// Released clients use these routes. They share the same owner checks and transactional writes.
const locations = "/me/saved-locations";
const item = locations + "/:id";
const startingLocation = "/me/default-starting-location";
const params = savedLocationIdParamsSchema;

router.get(locations, controller.list);
router.post(locations, validate({ body: savedLocationBodySchema }), controller.create);
router.get(item, validate({ params }), controller.get);
router.patch(item, validate({ params, body: updateSavedLocationBodySchema }), controller.update);
router.delete(item, validate({ params }), controller.delete);
router.get(startingLocation, controller.getDefault);
router.put(startingLocation, validate({ body: startingLocationSelectionSchema }), controller.setDefault);
router.delete(startingLocation, controller.clearDefault);

export default router;
