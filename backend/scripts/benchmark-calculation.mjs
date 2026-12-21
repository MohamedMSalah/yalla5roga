// Preload only in the disposable Swagger test client. Collect no URLs or payloads.
import { channel } from "node:diagnostics_channel";
const pending = new WeakMap();
const rows = [];
channel("undici:request:create").subscribe(({request}) => {
  if (request.method === "POST" && request.path.endsWith("/calculate")) {
    const sample = {start:performance.now()};
    pending.set(request,sample);
    rows.push(sample);
  }
});
channel("undici:request:headers").subscribe(({request,response}) => {
  const sample = pending.get(request);
  if (sample) sample.status = response.statusCode;
});
channel("undici:request:trailers").subscribe(({request}) => {
  const sample = pending.get(request);
  if (sample) sample.ms = performance.now()-sample.start;
});
process.once("exit", () => {
  const ok = rows.filter(r=>r.status === 200 && Number.isFinite(r.ms));
  const times = ok.map(r=>r.ms).sort((a,b)=>a-b);
  const pct = q => times[Math.ceil(q*times.length)-1];
  const conflicts = rows.filter(r=>r.status===409).length;
  console.log(JSON.stringify({operation:"calculate",success:times.length,conflicts,
    other:rows.length-times.length-conflicts,medianMs:pct(.5),p95Ms:pct(.95),p99Ms:pct(.99)}));
});
