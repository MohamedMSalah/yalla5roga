import { setTimeout } from "node:timers/promises";

export const maxCatalogIntervalSeconds = 366 * 86400;

export async function runCatalogSchedule({ signal, seconds, run, report, delay = setTimeout }: {
  signal: AbortSignal; seconds: number; run: () => Promise<unknown>; report: (error: unknown) => void;
  delay?: (ms: number, value: undefined, options: { signal: AbortSignal }) => Promise<unknown>;
}) {
  if (!Number.isInteger(seconds) || seconds < 1 || seconds > maxCatalogIntervalSeconds) throw new Error("Invalid scheduling interval");
  while (!signal.aborted) {
    try { await run(); }
    catch (error) { if (!signal.aborted) report(error); }
    // A monthly wait exceeds Node's signed 32-bit millisecond timer.
    for (let left = seconds; left > 0 && !signal.aborted; left -= 86400) {
      await delay(Math.min(left, 86400) * 1000, undefined, { signal }).catch(error => {
        if (!signal.aborted) throw error;
      });
    }
  }
}
