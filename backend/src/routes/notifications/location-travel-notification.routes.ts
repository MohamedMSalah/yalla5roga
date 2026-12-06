import { Router, type RequestHandler } from "express";
import { z } from "zod";
import { ownerResponse } from "../../controllers/users/saved-location.controller.js";
import { authMiddleware } from "../../middleware/auth.middleware.js";
import { validate } from "../../middleware/validate.middleware.js";
import {
  GetDepartureReminderPreferencesUseCase, InvalidateDepartureReminderUseCase,
  ScheduleDepartureReminderUseCase, UpdateDepartureReminderPreferencesUseCase,
} from "../../usecases/notifications/departure-reminder.usecases.js";

const preferencePath = "/api/users/me/departure-reminder-preferences";
const outingPath = "/api/outings/:outingId/my-departure-reminder";
const empty = z.strictObject({}).optional();

export function createLocationTravelNotificationRoutes(auth: RequestHandler = authMiddleware) {
  const router = Router();
  const get = new GetDepartureReminderPreferencesUseCase();
  const update = new UpdateDepartureReminderPreferencesUseCase();
  const schedule = new ScheduleDepartureReminderUseCase();
  const clear = new InvalidateDepartureReminderUseCase();
  const outingInputs = validate({ params: z.object({ outingId: z.uuid() }), body: empty, query: empty });

  router.get(preferencePath, auth, validate({ body: empty, query: empty }), ownerResponse(uid => get.execute(uid)));
  router.patch(preferencePath, auth, validate({ query: empty, body: z.strictObject({
    enabled: z.boolean().optional(),
    preparation_buffer_minutes: z.literal([0, 5, 10, 15, 30]).optional(),
  }).refine(value => Object.keys(value).length > 0, "Provide at least one preference") }),
  ownerResponse((uid, req) => update.execute(uid, req.body)));
  router.get(outingPath, auth, outingInputs, ownerResponse((uid, req) => schedule.execute(uid, req.params.outingId as string, false)));
  router.put(outingPath, auth, outingInputs, ownerResponse((uid, req) => schedule.execute(uid, req.params.outingId as string, true)));
  router.delete(outingPath, auth, outingInputs, ownerResponse((uid, req) => clear.execute(uid, req.params.outingId as string)));
  return router;
}

export default createLocationTravelNotificationRoutes();
