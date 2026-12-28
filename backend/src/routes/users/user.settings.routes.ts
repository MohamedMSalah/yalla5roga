import { Router } from "express";
import { ownerResponse } from "../../controllers/users/saved-location.controller.js";
import { validate } from "../../middleware/validate.middleware.js";
import { feedbackBody } from "../../validators/users/settings.validator.js";
import { SettingsUseCases } from "../../usecases/users/settings.usecases.js";

const settings = new SettingsUseCases();
const router = Router();
router.post("/me/feedback", validate({body:feedbackBody}),
  ownerResponse((uid,req) => settings.submit(uid,req.body),201));
export default router;
