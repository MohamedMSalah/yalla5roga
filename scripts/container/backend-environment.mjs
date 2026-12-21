// The local device target and split production backend share validation.
import { loadEnvironment } from "/app/scripts/environment.mjs";

const containerHealth = process.env.YALLA5ROGA_DOCKER_HEALTH;
const production = process.env.NODE_ENV === "production";
loadEnvironment(production ? "production" : "device");
if (production) {
  if (process.env.DEPLOYMENT_ENV !== "production" && process.env.DEPLOYMENT_ENV !== "staging") {
    throw new Error("Invalid DEPLOYMENT_ENV");
  }
  for (const key of ["API_BASE_URL", "TRUST_PROXY", "R2_BUCKET_NAME", "EXPECTED_R2_PRIVATE_BUCKET"]) {
    if (!process.env[key]?.trim()) throw new Error("Missing " + key);
  }
  if (process.env.SHARED_PRODUCTION_SERVICES === "true" || process.env.ROUTING_EXPANSION_BASE_URL) {
    throw new Error("Invalid production settings");
  }
  if (process.env.WHATSAPP_REVERSE_VERIFICATION_ENABLED === "true") {
    const { reverse } = await import("/app/backend/dist/services/whatsapp/verification.js");
    reverse();
  }
  if (process.env.WHATSAPP_INVITATIONS_ENABLED === "true") {
    const { hasAutomaticWhatsApp } = await import("/app/backend/dist/config/notifications.js");
    if (!hasAutomaticWhatsApp()) throw new Error("Missing WhatsApp invitation configuration");
  }
}
Object.assign(process.env, {
  HOST: "0.0.0.0",
  PORT: "3000",
  VALHALLA_ENABLED: "true",
  VALHALLA_BASE_URL: production ? "http://valhalla:8002" : "http://127.0.0.1:8002",
  YALLA5ROGA_DOCKER_HEALTH: containerHealth ?? "0",
});
