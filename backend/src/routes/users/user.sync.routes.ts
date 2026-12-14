import { Router } from "express";
import { provisioningAuthMiddleware } from "../../middleware/auth.middleware.js";
import { UserController } from "../../controllers/users/user.controller.js";
import { validate } from "../../middleware/validate.middleware.js";
import { syncUserBodySchema } from "../../validators/users/user.validator.js";

/**
 * @openapi
 * /api/users/sync:
 *   post:
 *     tags: [Users]
 *     summary: Sync a Firebase user into the database (canonical provisioning)
 *     description: >
 *       Use a Firebase custom session. To change the phone, provide the verified
 *       change challenge as phoneVerificationToken (id.credential). The bearer
 *       UID is retained. Pending invitations are linked without accepting them.
 *     operationId: syncUser
 *     requestBody:
 *       $ref: "#/components/requestBodies/SyncUser"
 *     responses:
 *       "200":
 *         description: Existing or newly created profile, plus invitation claim state
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/SyncUserResponse"
 *       "400":
 *         $ref: "#/components/responses/BadRequest"
 *       "401":
 *         $ref: "#/components/responses/Unauthorized"
 *       "409":
 *         description: The verified phone number belongs to another account
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/ErrorResponse"
 *       "500":
 *         $ref: "#/components/responses/InternalServerError"
 */
const router = Router();
const controller = new UserController();

// Static `/sync` must register before `/:id`.
router.post(
  "/sync",
  provisioningAuthMiddleware,
  validate({ body: syncUserBodySchema }),
  controller.sync,
);

export default router;
