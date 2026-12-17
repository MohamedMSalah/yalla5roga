import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";

// Conservative decimal units. Feed actual project/account totals, never local estimates.
export const limits = Object.freeze({
  postgres_bytes: 1e9, cu_hours_month: 100, neon_transfer_bytes_month: 5e9,
  r2_standard_gb_month: 10, class_a_month: 1e6, class_b_month: 1e7, worker_requests_day: 1e5,
});
export function assessUsage(usage, thresholds = [70,85,95]) {
  if (thresholds.length !== 3 || !thresholds.every((n,i) => Number.isFinite(n) &&
    n > (thresholds[i-1] ?? 0) && n <= 100)) throw Error("Use three increasing percentages");
  const metrics = Object.entries(limits).map(([key,limit]) => {
    const amount = usage[key];
    if (amount == null) return {key,limit,status:"unknown"};
    if (!Number.isFinite(amount) || amount < 0) throw Error("Invalid usage for " + key);
    const percent = amount / limit * 100;
    return {key,amount,limit,percent,status:["ok","warning","pause","stop"][thresholds.filter(n=>percent>=n).length]};
  });
  return {metrics, allow: metrics.every(x=>["ok","warning"].includes(x.status))};
}
if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  const {values} = parseArgs({options:{usage:{type:"string"},thresholds:{type:"string",default:"70,85,95"}}});
  const usage = values.usage ? JSON.parse(await readFile(values.usage,"utf8")) : {};
  const result = assessUsage(usage,values.thresholds.split(",").map(Number));
  console.log(JSON.stringify(result));
  if (!result.allow) process.exitCode=2;
}
