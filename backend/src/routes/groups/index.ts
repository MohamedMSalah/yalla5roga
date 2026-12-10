import { Router } from "express";
import { mountRoutes } from "../../monitoring/routes.js";
import { authMiddleware } from "../../middleware/auth.middleware.js";
import { CurrentUserLocationPreferencesController } from "../../controllers/users/location-privacy.controller.js";
import { validate } from "../../middleware/validate.middleware.js";
import { currentLocationPrivacySchema, locationExclusionParamsSchema } from "../../validators/users/location-privacy.validator.js";
import groupCrudRoutes from "./group.crud.routes.js";
import groupInvitationsRoutes from "./group.invitations.routes.js";
import groupMembersRoutes from "./group.members.routes.js";

const api = Router();
api.use(authMiddleware);
const locationPrivacy = new CurrentUserLocationPreferencesController();
const locationPrivacyPath = "/:groupId/cuser/location-privacy";
const params = locationExclusionParamsSchema;
api.get(locationPrivacyPath, validate({ params }), locationPrivacy.getGroup);
api.put(locationPrivacyPath, validate({ params, body: currentLocationPrivacySchema }), locationPrivacy.updateGroup);
api.delete(locationPrivacyPath, validate({ params }), locationPrivacy.clearGroup);

// Static collection routes precede dynamic IDs.
api.use(groupCrudRoutes);
api.use(groupInvitationsRoutes);
api.use(groupMembersRoutes);

const router = Router();
mountRoutes(router, "/api/groups", api);

export default router;
