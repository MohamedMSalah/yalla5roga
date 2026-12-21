import { installWhatsApp } from "./routes/auth/whatsapp.js";
import { sessionGate } from "./middleware/route-policy.js";
import { appCheck } from "./middleware/app-check.js";
import express from "express";
import cors from "cors";
import { serve, setup, type JsonObject } from "swagger-ui-express";
import { swaggerSpec } from "./config/swagger.js";
import routes from "./routes/index.js";
import { errorMiddleware } from "./middleware/error.middleware.js";
import { corsOrigin } from "./config/cors.js";
import { trustedProxyAddresses } from "./config/deployment.js";

import { apiRateLimit } from "./middleware/api-rate-limit.middleware.js";
import { workloadLimit } from "./middleware/workload.js";
import { databaseHealth, installHealth } from "./monitoring/health.js";
import { installInfrastructureHealth } from "./monitoring/infrastructure-health.js";
import { requestMonitoring, observeRequestIdentity } from "./monitoring/http.js";
import { registeredRoutes, compareSwagger } from "./monitoring/routes.js";
import { logger, errorCode } from "./monitoring/logger.js";
import { installMobileTelemetry } from "./monitoring/mobile.js";

const app = express();
app.disable("x-powered-by");
const trustedProxies = trustedProxyAddresses();
if (trustedProxies.length) app.set("trust proxy", trustedProxies);
app.use(requestMonitoring(() => routeInventory));
app.use((req, res, next) => {
  res.set("X-Frame-Options", "DENY");
  if (req.secure && process.env.NODE_ENV === "production") res.set("Strict-Transport-Security", "max-age=31536000");
  res.set({ "X-Content-Type-Options": "nosniff", "Referrer-Policy": "no-referrer" });
  next();
});

app.use(
  cors({
    origin: corsOrigin,
    credentials: true,
    allowedHeaders: ["X-Firebase-AppCheck", "Authorization", "Content-Type", "Accept", "If-Match", "Idempotency-Key",
      "X-Request-ID", "X-Correlation-ID", "X-Client-Source", "X-Request-Trigger", "traceparent", "sentry-trace"],
    exposedHeaders: ["Retry-After", "X-Request-ID", "X-Correlation-ID", "Server-Timing", "X-Cache-Status", "X-Route-Template"],
    methods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
  }),
);
app.use("/api", (_req, res, next) => {
  res.set({ "Cache-Control": "private, no-store", "Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'" });
  next();
}, apiRateLimit, appCheck, sessionGate(() => routeInventory), workloadLimit);
app.use("/monitoring/mobile", apiRateLimit);
installMobileTelemetry(app, () => routeInventory);
installWhatsApp(app);
app.use(express.json({ limit: "100kb", inflate: false }));
app.use(observeRequestIdentity);

/**
 * @openapi
 * /:
 *   get:
 *     tags: [System]
 *     summary: Process health
 *     description: Confirms the API process is running and accepting HTTP requests. Does not check the database.
 *     operationId: getRoot
 *     security: []
 *     responses:
 *       "200":
 *         description: The API process is accepting requests
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               required: [success, message]
 *               properties:
 *                 success:
 *                   type: boolean
 *                   example: true
 *                 message:
 *                   type: string
 *                   example: Yalla 5roga API is running
 */
app.get("/", (_req, res) => {
  res.json({
    success: true,
    message: "Yalla 5roga API is running",
  });
});

/**
 * @openapi
 * /health:
 *   get:
 *     tags: [System]
 *     summary: Database health
 *     description: Reports a recent lightweight database connectivity probe.
 *     operationId: getHealth
 *     security: []
 *     responses:
 *       "200":
 *         description: Database connection succeeded
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/HealthOk"
 *       "500":
 *         description: Database connection failed
 *         content:
 *           application/json:
 *             schema:
 *               $ref: "#/components/schemas/HealthError"
 */
app.get("/health", async (_req, res) => {
  if ((await databaseHealth()).available) {
    res.json({
      success: true,
      message: "OK",
      database: "connected",
    });
  } else {
    res.status(500).json({
      success: false,
      message: "Database connection failed",
      database: "disconnected",
      error: "Database unavailable",
    });
  }
});

installHealth(app);

/**
 * @openapi
 * /health/infrastructure:
 *   get:
 *     tags: [System]
 *     operationId: getInfrastructureHealth
 *     summary: Check the Docker infrastructure from inside the application container
 *     security: []
 *     responses:
 *       "200":
 *         description: The configured infrastructure passed its probes
 *         content:
 *           application/json:
 *             schema: { $ref: "#/components/schemas/DockerInfrastructureHealth" }
 *       "404":
 *         description: Docker diagnostics are disabled or the connection is not from loopback
 *       "503":
 *         description: One or more infrastructure probes failed
 *         content:
 *           application/json:
 *             schema: { $ref: "#/components/schemas/DockerInfrastructureHealth" }
 * components:
 *   schemas:
 *     DockerInfrastructureHealth:
 *       type: object
 *       required: [success, status, startupMs, checks]
 *       properties:
 *         success: { type: boolean }
 *         status: { type: string, enum: [ready, unavailable] }
 *         startupMs: { type: integer, nullable: true }
 *         checks:
 *           type: object
 *           required: [prisma, neon, migrations, backendToValhalla, egyptGraph, smartMeetup]
 *           properties:
 *             prisma: { $ref: "#/components/schemas/DockerInfrastructureCheck" }
 *             neon: { $ref: "#/components/schemas/DockerInfrastructureCheck" }
 *             migrations: { $ref: "#/components/schemas/DockerInfrastructureCheck" }
 *             backendToValhalla: { $ref: "#/components/schemas/DockerInfrastructureCheck" }
 *             egyptGraph: { $ref: "#/components/schemas/DockerInfrastructureCheck" }
 *             smartMeetup: { $ref: "#/components/schemas/DockerInfrastructureCheck" }
 *     DockerInfrastructureCheck:
 *       type: object
 *       required: [status]
 *       properties:
 *         status: { type: string, enum: [ready, unavailable, disabled, postgresql, pending, failed, diverged] }
 *         latencyMs: { type: number }
 *         port: { type: integer, minimum: 1, maximum: 65535 }
 *         pending: { type: array, items: { type: string } }
 *         failed: { type: array, items: { type: string } }
 *         unexpected: { type: array, items: { type: string } }
 *         graphVersion: { type: string }
 *         matrix: { type: boolean }
 */
installInfrastructureHealth(app);
if (process.env.NODE_ENV !== "production") {
  app.get("/api-docs/openapi.json", (_req, res) => { res.json(swaggerSpec); });
  app.use("/api-docs", serve, setup(swaggerSpec as JsonObject, {
    customSiteTitle: "Yalla 5roga API",
    swaggerOptions: { persistAuthorization: false },
  }));
}

app.use(routes);
app.use((_req, res) => {
  res.status(404).json({ success: false, message: "Route not found" });
});
app.use(errorMiddleware);

export const routeInventory = (() => {
  try { return registeredRoutes(app); }
  catch (error) {
    logger.warn({ errorCode: errorCode(error) }, "Route inventory unavailable");
    return [];
  }
})();
export const swaggerCoverage = compareSwagger(routeInventory, swaggerSpec);

export default app;
