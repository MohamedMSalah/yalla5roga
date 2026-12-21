import { collect, increment, observe } from "../../monitoring/metrics.js";

type Kind = "route" | "sources_to_targets" | "expansion" | "isochrone" | "status" | "meetup";
type Ticket = { kind: Kind; owner: string; queued: number; start(): void };
export class QueueFull extends Error {}

// Parent searches use a separate lane so they never hold a child HTTP permit.
export class RoutingQueue {
  private readonly waiting = new Set<Ticket>();
  private readonly running = new Set<Ticket>();
  private lastOwner?: string;

  constructor(private readonly slots: number, private readonly capacity = slots * 4) {}

  get depth() { return this.waiting.size; }
  get active() { return this.running.size; }

  private available(kind: Kind) {
    if (this.active >= this.slots) return false;
    const bulk = (k: Kind) => k === "isochrone" || k === "expansion" || k === "sources_to_targets";
    if (!bulk(kind)) return true;
    const active = [...this.running].filter(t => bulk(t.kind));
    if (active.length >= Math.max(1, this.slots - 1)) return false;
    return kind === "sources_to_targets" || active.filter(t => t.kind !== "sources_to_targets").length < Math.max(1, Math.floor(this.slots / 2));
  }

  private drain() {
    while (this.active < this.slots) {
      let best: Ticket | undefined;
      let lowest = Infinity;
      for (const t of this.waiting) {
        if (!this.available(t.kind)) continue;
        // Bounded penalties let older requests overtake even a continuous stream of routes.
        const occupied = [...this.running].filter(r => r.owner === t.owner).length;
        const score = t.queued + 200 * occupied + (t.owner === this.lastOwner ? 100 : 0)
          + (t.kind === "route" || t.kind === "status" ? 0 : 150);
        if (score < lowest) { best = t; lowest = score; }
      }
      if (!best) return;
      this.waiting.delete(best);
      this.running.add(best);
      this.lastOwner = best.owner;
      best.start();
    }
  }

  async acquire(kind: Kind, owner: string, signal: AbortSignal): Promise<() => void> {
    signal.throwIfAborted();
    if (!this.available(kind) && this.depth >= this.capacity) {
      increment("routing_rejected_total", { kind });
      throw new QueueFull();
    }
    return new Promise((resolve, reject) => {
      const ticket = { kind, owner, queued: performance.now(), start: () => {
        signal.removeEventListener("abort", cancel);
        const start = performance.now();
        observe("routing_wait_seconds", (start - ticket.queued) / 1000, { kind });
        resolve(() => {
          if (!this.running.delete(ticket)) return;
          observe("routing_execution_seconds", (performance.now() - start) / 1000, { kind });
          this.drain();
        });
      } };
      const cancel = () => {
        this.waiting.delete(ticket);
        increment("routing_cancelled_total", { kind });
        reject(signal.reason);
      };
      signal.addEventListener("abort", cancel, { once: true });
      this.waiting.add(ticket);
      observe("routing_queue_depth", this.depth - 1, { kind }, "count");
      this.drain();
    });
  }
}

export function monitoredQueue(name: string, slots: number) {
  const queue = new RoutingQueue(slots);
  collect(name, () => ({
    [name + "_queue_active"]: queue.active,
    [name + "_queue_waiting"]: queue.depth,
  }));
  return queue;
}
