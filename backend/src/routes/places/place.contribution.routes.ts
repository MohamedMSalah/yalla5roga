import { Router } from "express";
import { authMiddleware } from "../../middleware/auth.middleware.js";
import { requirePlaceCurator } from "../../middleware/place-curator.middleware.js";
import { limitPlaceReviewActions } from "../../middleware/place-review-rate-limit.middleware.js";
import { validate } from "../../middleware/validate.middleware.js";
import { PlaceContributionUseCases } from "../../usecases/places/place-contribution.usecases.js";
import { contributionBody, contributionId, contributionPage, decisionBody } from "../../validators/places/place-contribution.validator.js";

export function createContributionRoutes(auth = authMiddleware) {
  const router = Router();
  const cases = new PlaceContributionUseCases();
  const page = validate({ query: contributionPage });
  router.use("/contributions", (_req, res, next) => {
    res.set("Cache-Control", "private, no-store");
    next();
  });
  router.post("/contributions", auth, limitPlaceReviewActions(20), validate({ body: contributionBody }),
    async (req, res) => res.json({ success: true, data: await cases.submit(req.user!.uid, req.body) }));
  router.get("/contributions", auth, page, async (req, res) =>
    res.json({ success: true, data: await cases.mine(req.user!.uid, contributionPage.parse(req.query)) }));
  router.get("/contributions/queue", auth, requirePlaceCurator, page, async (req, res) =>
    res.json({ success: true, data: await cases.queue(req.user!.uid, contributionPage.parse(req.query)) }));
  router.patch("/contributions/:id/decision", auth, requirePlaceCurator, limitPlaceReviewActions(120),
    validate({ params: contributionId, body: decisionBody }), async (req, res) =>
      res.json({ success: true, data: await cases.decide(req.user!.uid, contributionId.parse(req.params).id, req.body) }));
  return router;
}

export default createContributionRoutes();
