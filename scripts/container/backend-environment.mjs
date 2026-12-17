// Runtime helper for the unified container image.
import { loadEnvironment } from "/app/scripts/environment.mjs";

const containerHealth = process.env.YALLA5ROGA_DOCKER_HEALTH;
loadEnvironment("device");
Object.assign(process.env, {
  HOST: "0.0.0.0",
  PORT: "3000",
  VALHALLA_ENABLED: "true",
  VALHALLA_BASE_URL: "http://127.0.0.1:8002",
  YALLA5ROGA_DOCKER_HEALTH: containerHealth ?? "0",
});
