import test from "node:test";
import assert from "node:assert/strict";
import { assessUsage, limits } from "../scripts/places-quota.mjs";
test("usage requires all metrics and protects each threshold",()=>{
  const usage=Object.fromEntries(Object.keys(limits).map(k=>[k,0]));
  assert.equal(assessUsage({}).allow,false);
  for(const [amount,status] of [[69,"ok"],[70,"warning"],[85,"pause"],[95,"stop"]]){
    const result=assessUsage({...usage,cu_hours_month:amount});
    assert.equal(result.metrics.find(x=>x.key==="cu_hours_month").status,status);
    assert.equal(result.allow,amount<85);
  }
  assert.throws(()=>assessUsage(usage,[90,80,95]));
  assert.throws(()=>assessUsage({...usage,postgres_bytes:-1}));
});
