import { raw, Router } from "express";
import { mountRoutes } from "../../monitoring/routes.js";
import { authMiddleware } from "../../middleware/auth.middleware.js";
import { getMediaConfig } from "../../config/media.js";
import { getMockStorageAdapter } from "../../services/media/mock-storage.adapter.js";
import { chatAudioMimeTypes } from "../../services/media/audio-validation.js";
import { imageMimeTypes } from "../../services/media/image-optimization.js";
import { NotFoundError, ValidationError } from "../../utils/errors.js";
import mediaRoutes, { mediaReadRoutes } from "./media.routes.js";

/**
 * Development-only storage routes backing the MockStorageAdapter. They exist
 * so the full direct-upload flow (presign → client PUT → confirm → signed
 * GET) works without Cloudflare credentials. Registered only while the media
 * provider resolves to `mock`; real R2 credentials remove them entirely.
 * Unauthenticated by design: presigned-style URLs cannot carry the Firebase
 * Bearer header the client sends to API routes, and the keys are unguessable.
 */
function createMockStorageRoutes(): Router {
  const adapter = getMockStorageAdapter(getMediaConfig().mockBaseUrl);
  const mockRoutes = Router();

  mockRoutes.put("/mock-upload/:key", raw({ type: [...imageMimeTypes, ...chatAudioMimeTypes], limit: getMediaConfig().maxUploadBytes, inflate: false }), (req, res, next) => {
    try {
      if (!Buffer.isBuffer(req.body)) throw new Error();
      const key = req.params.key as string;
      adapter.store(key, req.body, req.get("Content-Type") ?? null);
      res.status(200).json({ success: true, data: { key, size: req.body.byteLength } });
    } catch {
      next(new ValidationError("Invalid or expired media upload"));
    }
  });

  mockRoutes.get("/mock-download/:key", (req, res, next) => {
    try {
      const key = req.params.key as string;
      const object = adapter.load(key);
      if (!object) throw new NotFoundError("Media object");
      const full = Buffer.from(object.bytes);
      const total = full.byteLength;
      res.setHeader("Content-Type", object.contentType ?? "application/octet-stream");
      res.setHeader("Cache-Control", "private, max-age=300");
      res.setHeader("Accept-Ranges", "bytes");
      const range = req.headers.range;
      if (typeof range === "string") {
        const match = /^bytes=(\d+)-(\d*)$/.exec(range.trim());
        if (!match) {
          res.setHeader("Content-Range", `bytes */${total}`);
          res.status(416).end();
          return;
        }
        const start = Number.parseInt(match[1]!, 10);
        const parsedEnd = match[2] ? Number.parseInt(match[2], 10) : undefined;
        const end = Math.min(parsedEnd ?? total - 1, total - 1);
        if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end) || start >= total || start > end) {
          res.setHeader("Content-Range", `bytes */${total}`);
          res.status(416).end();
          return;
        }
        res.setHeader("Content-Range", `bytes ${start}-${end}/${total}`);
        res.setHeader("Content-Length", String(end - start + 1));
        res.status(206).end(full.subarray(start, end + 1));
        return;
      }
      res.setHeader("Content-Length", String(total));
      res.end(full);
    } catch (error) {
      next(error);
    }
  });

  return mockRoutes;
}

const api = Router();
if (process.env.NODE_ENV !== "production" && getMediaConfig().provider === "mock") {
  api.use(createMockStorageRoutes());
}
api.use(mediaReadRoutes);
api.use(authMiddleware);
api.use(mediaRoutes);

const router = Router();
mountRoutes(router, "/api/media", api);

export default router;
