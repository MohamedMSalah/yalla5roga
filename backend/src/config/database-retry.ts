import { setTimeout as delay } from "node:timers/promises";
import { errorCode } from "../monitoring/logger.js";

const transient = new Set(["P1001", "P1002", "P1017", "P2024"]);

export async function retryDatabaseStartup<T>(
  run: () => Promise<T>,
  reset: () => Promise<void>,
  onRetry: (attempt: number, code: string, delayMs: number) => void,
  wait: (ms: number) => Promise<unknown> = ms => delay(ms),
  random: () => number = Math.random,
): Promise<T> {
  for (let attempt = 1; attempt <= 3; attempt++) {
    try {
      return await run();
    } catch (error) {
      const code = errorCode(error);
      if (attempt === 3 || !transient.has(code)) throw error;
      // A successful $connect followed by a failed query can leave a stale pool.
      await reset();
      const baseMs = 500 * 2 ** (attempt - 1);
      const delayMs = baseMs + Math.floor(random() * 250);
      onRetry(attempt, code, delayMs);
      await wait(delayMs);
    }
  }
  throw new Error("Database startup attempts exhausted");
}
