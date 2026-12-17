import { z } from "zod";
import { Router } from "express";
import { CatalogController } from "../../controllers/places/catalog.controller.js";
import { authMiddleware } from "../../middleware/auth.middleware.js";
import { requirePlaceCurator } from "../../middleware/place-curator.middleware.js";
import { compactRequest, compactDiscovery, personalDiscovery } from "../../services/places/compact-discovery.js";
const router = Router(),
  controller = new CatalogController();
router.post("/compact", async (req,res,next)=>{
  try {
    res.set("Cache-Control","private, no-store");
    const data=await compactDiscovery(compactRequest.parse(req.body));
    res.json({success:true,data});
  } catch(error){next(error);}
});
router.post("/compact/history",authMiddleware,async(req,res,next)=>{
  try {
    res.set("Cache-Control","private, no-store");
    const {cursor}=z.strictObject({cursor:z.uuid().optional()}).parse(req.body??{});
    res.json({success:true,data:await personalDiscovery(req.user!.uid,cursor)});
  } catch(error){next(error);}
});
router.get("/geojson", controller.geojson);
router.get("/recommendations", controller.recommendations);
router.get("/licenses", controller.licenses);
router.get("/categories", controller.categories);
router.get("/vibes", controller.vibes);
router.get("/geography", controller.geography);
router.get("/version", controller.version);
router.get("/changes", controller.changes);
router.get(
  "/sync/status",
  authMiddleware,
  requirePlaceCurator,
  controller.status,
);
router.get(
  "/sync/history",
  authMiddleware,
  requirePlaceCurator,
  controller.history,
);
router.post("/sync", authMiddleware, requirePlaceCurator, controller.sync);
export default router;
