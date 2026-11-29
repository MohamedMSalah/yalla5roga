import type { Request } from "express";
import { Router } from "express";
import { z } from "zod";
import { ownerResponse } from "../controllers/users/saved-location.controller.js";
import { authMiddleware } from "../middleware/auth.middleware.js";
import { validate } from "../middleware/validate.middleware.js";
import { GetMyMeetupRouteUseCase, GetMyOutingRouteUseCase } from "../usecases/routing/route-preview.usecases.js";
import { GetMyMeetupTravelEstimatesUseCase } from "../usecases/routing/meetup-travel-estimates.usecases.js";
import { configuredRoutingCapabilities } from "../services/routing/valhalla-route-preview.service.js";

const router = Router();

function requestSignal(req: Request): AbortSignal {
  const controller = new AbortController();
  if (req.res?.destroyed) controller.abort();
  else req.res?.once("close", () => controller.abort());
  return controller.signal;
}

router.get("/api/routing/capabilities", async (req, res) => {
  res.json({ success: true, data: await configuredRoutingCapabilities(requestSignal(req)) });
});

const meetup = new GetMyMeetupRouteUseCase();
const outing = new GetMyOutingRouteUseCase();
const estimates = new GetMyMeetupTravelEstimatesUseCase();
const empty = z.strictObject({}).optional();
const calculation = z.strictObject({
  calculation_id: z.uuid(),
  input_version: z.string().regex(/^[1-9]\d*$/).refine(value => Number.isSafeInteger(Number(value))),
});

router.get("/api/smart-meetups/:sessionId/results/my-travel-estimates", authMiddleware, validate({
  params: z.object({ sessionId: z.uuid() }), body: empty, query: calculation,
}), ownerResponse((uid, req) => estimates.execute(uid, String(req.params.sessionId).toLowerCase(),
  String(req.query.calculation_id).toLowerCase(), Number(req.query.input_version), requestSignal(req))));

router.get("/api/smart-meetups/:sessionId/recommendations/:placeId/my-route", authMiddleware, validate({
  params: z.object({ sessionId: z.uuid(), placeId: z.uuid() }), body: empty, query: calculation,
}), ownerResponse((uid, req) => meetup.execute(uid, String(req.params.sessionId).toLowerCase(),
  String(req.params.placeId).toLowerCase(), String(req.query.calculation_id).toLowerCase(), Number(req.query.input_version),
  requestSignal(req))));

router.get("/api/outings/:outingId/my-route", authMiddleware, validate({
  params: z.object({ outingId: z.uuid() }), body: empty, query: empty,
}), ownerResponse((uid, req) => outing.execute(uid, String(req.params.outingId).toLowerCase(), requestSignal(req))));

export default router;
