import type { Request } from "express";
import { Router } from "express";
import { z } from "zod";
import { ownerResponse } from "../controllers/users/saved-location.controller.js";
import { authMiddleware } from "../middleware/auth.middleware.js";
import { validate } from "../middleware/validate.middleware.js";
import { GetMyOutingRouteUseCase } from "../usecases/routing/route-preview.usecases.js";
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

const outing = new GetMyOutingRouteUseCase();
const empty = z.strictObject({}).optional();
router.get("/api/outings/:outingId/my-route", authMiddleware, validate({
  params: z.object({ outingId: z.uuid() }), body: empty, query: empty,
}), ownerResponse((uid, req) => outing.execute(uid, String(req.params.outingId).toLowerCase(), requestSignal(req))));

export default router;
