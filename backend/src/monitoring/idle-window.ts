import { performance } from "node:perf_hooks";

// Exclusive worker on one VPS. Leave off for independent database writers.
export const idleEnabled = process.env.YALLA_NEON_IDLE === "1" &&
  process.env.YALLA_WORKER_LOCK === "1";

const frequent = new Set(["notification_worker", "complete_outings", "close_voting", "account_deletion"]);
const minute = 60_000;

export class IdleWindow {
  private generation = 0;
  private nextCheck = 0;
  private until = 0;
  private checking?: Promise<void>;

  constructor(private clock = () => performance.now()) { this.wake(); }

  wake() {
    this.generation++;
    this.until = 0;
    this.nextCheck = this.clock() + minute;
  }

  get sleeping() { return this.clock() < this.until; }

  async defer(name: string, hasWork: () => Promise<boolean>) {
    // Align the next inspection with the existing 15-minute privacy sweep.
    if (name === "meetup_expiry") this.wake();
    if (!frequent.has(name)) return false;
    if (this.sleeping || this.clock() < this.nextCheck) return this.sleeping;
    if (!this.checking) {
      const generation = this.generation;
      const started = this.clock();
      this.checking = (async () => {
        try {
          if (!await hasWork() && generation === this.generation) {
            this.until = started + 15 * minute;
          }
        } finally {
          this.nextCheck = this.clock() + minute;
        }
      })().finally(() => { this.checking = undefined; });
    }
    try { await this.checking; }
    catch { return false; } // Uncertain state always runs the normal work.
    return this.sleeping;
  }
}

export const databaseWindow = new IdleWindow();
