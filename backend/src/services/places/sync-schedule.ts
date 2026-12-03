import { setTimeout } from "node:timers/promises";

export async function runCatalogSchedule({ signal, seconds, run, report, delay = setTimeout }: {
  signal: AbortSignal; seconds: number; run: () => Promise<unknown>; report: (error: unknown) => void;
  delay?: (ms: number, value: undefined, options: { signal: AbortSignal }) => Promise<unknown>;
}) {
  if (!Number.isInteger(seconds) || seconds < 1 || seconds > 2_147_483) throw new Error("Invalid scheduling interval");
  while (!signal.aborted) {
    try { await run(); }
    catch (error) { if (!signal.aborted) report(error); }
    if (!signal.aborted) await delay(seconds * 1000, undefined, { signal }).catch(error => {
      if (!signal.aborted) throw error;
    });
  }
}
