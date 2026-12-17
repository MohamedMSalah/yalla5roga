// Opt-in subscriber. Never collect arguments, URLs, payloads or credentials.
import { subscribe } from "node:diagnostics_channel";
import { appendFileSync, mkdirSync } from "node:fs";
import { basename } from "node:path";

const run = process.env.YALLA_TIMING_RUN;
if (!/^[a-z0-9_-]{1,40}$/.test(run ?? "")) throw new Error("Choose a new YALLA_TIMING_RUN identifier");
const dir = new URL(`../.places-data/timings-${run}/`, import.meta.url);
mkdirSync(dir, { recursive: true });
const file = new URL(`${process.pid}.jsonl`, dir);
const suite = basename(process.argv[1] ?? "").replace(/[^\w.-]/g, "");
const rows = [];
function flush() {
  if (rows.length) appendFileSync(file, rows.splice(0).join("\n") + "\n");
}
for (const type of ["http", "prisma"]) {
  subscribe(`yalla.${type}.timing`, event => {
    rows.push(JSON.stringify({ suite, type, ...event }));
  });
}
setInterval(flush, 1000).unref();
process.on("exit", flush);
