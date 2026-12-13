import { Router } from "express";
import { MediaController } from "../../controllers/media/media.controller.js";
import { optionalAuthMiddleware } from "../../middleware/auth.middleware.js";
import { validate } from "../../middleware/validate.middleware.js";
import {
  mediaIdParamsSchema,
  requestUploadBodySchema,
  signedUrlsBodySchema,
} from "../../validators/media/media.validator.js";

/**
 * @openapi
 * /api/media/upload-url:
 *   post:
 *     tags: [Media]
 *     summary: Request a direct-to-R2 upload URL
 *     description: >
 *       Creates a `pending` media asset and returns a short-lived presigned PUT
 *       URL for a private staging key. The client uploads the file bytes
 *       directly to Cloudflare R2 or local mock storage. When `media_id` is sent the
 *       upload URL is re-issued for that still-pending asset (expired URL retry);
 *       the re-issued intent keeps the stored purpose, so a place asset cannot
 *       be refreshed under another purpose. `place` intents require the caller's
 *       Firebase UID in the server-only `PLACES_CURATOR_UIDS` allowlist (403
 *       otherwise); profile, group, outing, and chat uploads are unchanged.
 *     operationId: requestMediaUploadUrl
 *     requestBody:
 *       $ref: "#/components/requestBodies/MediaUploadRequest"
 *     responses:
 *       "201":
 *         description: Upload intent with a presigned PUT URL
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/MediaUploadIntentResponse"
 *       "400":
 *         $ref: "#/components/responses/BadRequest"
 *       "401":
 *         $ref: "#/components/responses/Unauthorized"
 *       "403":
 *         $ref: "#/components/responses/Forbidden"
 *       "404":
 *         $ref: "#/components/responses/NotFound"
 *       "409":
 *         description: The requested asset is not pending or belongs to another user
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/ErrorResponse"
 *       "500":
 *         $ref: "#/components/responses/InternalServerError"
 * /api/media/signed-urls:
 *   post:
 *     tags: [Media]
 *     summary: Resolve delivery URLs for up to 50 media assets
 *     description: >
 *       Returns a CDN URL for approved assets in the catalog bucket or a short-lived
 *       signed GET URL for authorized objects in private storage. Every asset is access-checked; assets the caller cannot
 *       view (or that do not exist) are omitted instead of failing the batch.
 *       With no Firebase session, only photos attached to visible reviews are eligible.
 *       Clients should cache images by `media_id`, never by the signing URL.
 *     operationId: getMediaDeliveryUrls
 *     security:
 *       - {}
 *       - bearerAuth: []
 *     requestBody:
 *       $ref: "#/components/requestBodies/MediaSignedUrlsRequest"
 *     responses:
 *       "200":
 *         description: Accessible delivery URLs
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/MediaUrlListResponse"
 *       "400":
 *         $ref: "#/components/responses/BadRequest"
 *       "500":
 *         $ref: "#/components/responses/InternalServerError"
 * /api/media/{id}/confirm:
 *   post:
 *     tags: [Media]
 *     summary: Confirm a direct upload
 *     description: >
 *       Checks the actual bytes, image format, dimensions and size, then
 *       stores the validated image at a new server-owned private key.
 *       Invalid uploads are rejected and discarded. Only the owner may confirm.
 *       Place-purpose assets additionally require a curator account (403).
 *       Place publication requires a separate curator rights and identity decision.
 *     operationId: confirmMediaUpload
 *     parameters:
 *       - $ref: "#/components/parameters/UuidId"
 *     responses:
 *       "200":
 *         description: Verified asset
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/MediaAssetResponse"
 *       "400":
 *         $ref: "#/components/responses/BadRequest"
 *       "401":
 *         $ref: "#/components/responses/Unauthorized"
 *       "403":
 *         $ref: "#/components/responses/Forbidden"
 *       "404":
 *         $ref: "#/components/responses/NotFound"
 *       "409":
 *         description: Upload missing in storage or already failed
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/ErrorResponse"
 *       "503":
 *         description: Image validation or storage temporarily unavailable
 *       "500":
 *         $ref: "#/components/responses/InternalServerError"
 * /api/media/{id}/url:
 *   get:
 *     tags: [Media]
 *     summary: Get a delivery URL for one media asset
 *     description: >
 *       Approved catalog-bucket assets return the CDN URL. Other authorized assets
 *       use short-lived signed GET URLs. Authorization uses V2 provenance and
 *       discoverability, entity membership, or ownership. Without a Firebase
 *       session, only photos attached to visible reviews are eligible. Access
 *       denied returns 403. Missing or not-ready assets return 404.
 *     operationId: getMediaDeliveryUrl
 *     security:
 *       - {}
 *       - bearerAuth: []
 *     parameters:
 *       - $ref: "#/components/parameters/UuidId"
 *     responses:
 *       "200":
 *         description: Delivery URL
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/MediaUrlResponse"
 *       "400":
 *         $ref: "#/components/responses/BadRequest"
 *       "403":
 *         $ref: "#/components/responses/Forbidden"
 *       "404":
 *         $ref: "#/components/responses/NotFound"
 *       "500":
 *         $ref: "#/components/responses/InternalServerError"
 * /api/media/{id}:
 *   delete:
 *     tags: [Media]
 *     summary: Delete a media asset
 *     description: >
 *       Deletes the R2 object and its metadata row. Owner only; other users
 *       receive 404 so asset existence is not leaked. Place-purpose assets
 *       additionally require a curator account (403). Profile and group references
 *       are detached in the database. Published attachments and historical covers
 *       must be resolved before deletion (409).
 *     operationId: deleteMediaAsset
 *     parameters:
 *       - $ref: "#/components/parameters/UuidId"
 *     responses:
 *       "200":
 *         description: Asset deleted
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/MediaDeletedResponse"
 *       "401":
 *         $ref: "#/components/responses/Unauthorized"
 *       "403":
 *         $ref: "#/components/responses/Forbidden"
 *       "404":
 *         $ref: "#/components/responses/NotFound"
 *       "409":
 *         $ref: "#/components/responses/Conflict"
 *       "500":
 *         $ref: "#/components/responses/InternalServerError"
 */
const router = Router();
const controller = new MediaController();
export const mediaReadRoutes = Router();

// Static paths before dynamic `/:id`.
router.post(
  "/upload-url",
  validate({ body: requestUploadBodySchema }),
  controller.createUpload,
);
mediaReadRoutes.post(
  "/signed-urls",
  optionalAuthMiddleware,
  validate({ body: signedUrlsBodySchema }),
  controller.getAssetUrls,
);
router.post(
  "/:id/confirm",
  validate({ params: mediaIdParamsSchema }),
  controller.confirm,
);
mediaReadRoutes.get(
  "/:id/url",
  optionalAuthMiddleware,
  validate({ params: mediaIdParamsSchema }),
  controller.getAssetUrl,
);
router.delete(
  "/:id",
  validate({ params: mediaIdParamsSchema }),
  controller.remove,
);

export default router;
