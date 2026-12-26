import { getAppCheck } from "firebase-admin/app-check";
import type { RequestHandler } from "express";
import { initFirebase } from "../config/firebase.js";
import { recordRequestError } from "../monitoring/http.js";
import { increment } from "../monitoring/metrics.js";

type Mode = "off" | "monitor" | "enforce";
type Verify = (token: string) => Promise<{ appId: string; token: { exp: number } }>;

export function appCheckPolicy(env: NodeJS.ProcessEnv) {
  const production = env.NODE_ENV === "production";
  const mode = env.APP_CHECK_MODE ?? (production ? "monitor" : "off");
  const apps = new Set((env.APP_CHECK_APP_IDS ?? "").split(",").map(id => id.trim()).filter(Boolean));
  if (mode !== "monitor" && mode !== "enforce" && !(mode === "off" && !production)) {
    throw new Error("Invalid APP_CHECK_MODE");
  }
  if (mode === "enforce" && !apps.size) throw new Error("APP_CHECK_APP_IDS required for enforcement");
  return { mode: mode as Mode, apps };
}

const policy = appCheckPolicy(process.env);
const verify: Verify = async token => {
  initFirebase();
  return getAppCheck().verifyToken(token);
};

export async function attest(raw: unknown, transport: "http" | "socket", config = policy, check = verify) {
  if (config.mode === "off") return { allowed: true, expires: Infinity };
  let outcome = "missing";
  let expires = Infinity;
  if (raw !== undefined) {
    outcome = "invalid";
    if (typeof raw === "string" && raw.length > 0 && raw.length <= 8192) {
      try {
        const result = await check(raw);
        const end = result.token.exp * 1000;
        if (Number.isFinite(end) && end > Date.now()) {
          outcome = !config.apps.size || config.apps.has(result.appId) ? "valid" : "unregistered";
          if (config.mode === "enforce") expires = end;
        }
      } catch { /* Only emit a bounded counter. */ }
    }
  }
  increment("app_check_total", { transport, outcome });
  return { allowed: config.mode === "monitor" || outcome === "valid", expires };
}

export const appCheck: RequestHandler = async (req, res, next) => {
  if ((await attest(req.get("X-Firebase-AppCheck"), "http")).allowed) return next();
  recordRequestError("APP_CHECK_REQUIRED");
  res.status(401).json({ success: false, code: "APP_CHECK_REQUIRED", message: "App verification required" });
};
