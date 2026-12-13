import assert from "node:assert/strict";
import test from "node:test";
import { once } from "node:events";
import { operations } from "../src/middleware/route-policy.js";
import app, { routeInventory, swaggerCoverage } from "../src/app.js";
import { appCheckPolicy, attest } from "../src/middleware/app-check.js";
import { eventBudget } from "../src/realtime/socket-server.js";
import { loginBodySchema, signupBodySchema } from "../src/validators/auth/auth.validator.js";
import { updateUserBodySchema } from "../src/validators/users/user.validator.js";

test("production attestation cannot silently switch off or enforce without registered apps", () => {
  assert.throws(() => appCheckPolicy({ NODE_ENV: "production", APP_CHECK_MODE: "off" }));
  assert.throws(() => appCheckPolicy({ APP_CHECK_MODE: "enforce" }));
  assert.equal(appCheckPolicy({ NODE_ENV: "production" }).mode, "monitor");
});

for (const transport of ["http", "socket"] as const) {
  test(transport + " app proof checks expiry, verifier failure and registered app", async () => {
    const enforce = appCheckPolicy({ APP_CHECK_MODE: "enforce", APP_CHECK_APP_IDS: "fixture" });
    const verify = async (appId: string) => ({ appId, token: { exp: Date.now()/1000 + 10 } });
    assert.equal((await attest(undefined,transport,enforce,verify)).allowed,false);
    assert.equal((await attest("other",transport,enforce,verify)).allowed,false);
    assert.equal((await attest("fixture",transport,enforce,verify)).allowed,true);
    assert.equal((await attest("fixture",transport,enforce,async () => ({appId:"fixture",token:{exp:1}}))).allowed,false);
    assert.equal((await attest("fixture",transport,enforce,async () => {throw Error();})).allowed,false);
    assert.equal((await attest(undefined,transport,{...enforce,mode:"monitor"},verify)).allowed,true);
  });
}

test("every REST operation has an explicit session policy", () => {
  const registered = routeInventory.filter(r=>r.path.startsWith("/api/")).map(r=>r.method+" "+r.path);
  assert.deepEqual(registered.sort(),Object.values(operations).flat().filter(key=>!key.includes("/mock-") || registered.includes(key)).sort());
});

test("served OpenAPI and REST enforce private caching, identity and auth quotas", async () => {
  const server = app.listen(0,"127.0.0.1");
  try {
    await once(server,"listening");
    const address = server.address();
    assert.ok(address && typeof address !== "string");
    const base = "http://127.0.0.1:" + address.port;
    const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as any;
    assert.deepEqual(swaggerCoverage.undocumented,[]);
    const path = "/api/users/cuser";
    assert.ok(spec.paths[path].get.parameters.some((p:{name:string})=>p.name==="X-Firebase-AppCheck"));
    const denied = await fetch(base + path);
    assert.equal(denied.status,401);
    assert.equal(denied.headers.get("cache-control"),"private, no-store");
    assert.equal(denied.headers.get("x-frame-options"),"DENY");
    await denied.text();
    assert.equal(spec.components.schemas.LoginRequest.additionalProperties,false);
    for(let i=1;i<=21;i++){
      const response = await fetch(base + "/api/auth/login",{
        method:"POST",headers:{"Content-Type":"application/json"},
        body:JSON.stringify({phone:"12345678",password:"fixture",role:"admin"}),
      });
      assert.equal(response.status,i===21?429:400);
      if(i===21) assert.ok(response.headers.has("retry-after"));
      assert.doesNotMatch(await response.text(),/fixture|stack|Prisma/);
    }
  } finally {
    server.closeAllConnections();
    server.close();
  }
});

test("bounded socket budgets are independent and reset", () => {
  const allow = eventBudget();
  for(let i=0;i<15;i++) assert.equal(allow("data:reconcile",1),true);
  assert.equal(allow("data:reconcile",1),false);
  assert.equal(allow("outing:leave",1),true);
  assert.equal(allow("data:reconcile",10001),true);
});

test("identity and privilege fields are rejected on account commands", () => {
  assert.equal(loginBodySchema.safeParse({phone:"12345678",password:"example",uid:"other"}).success,false);
  assert.equal(signupBodySchema.safeParse({name:"test",phone:"12345678",password:"example",phoneVerificationToken:"fixture",role:"admin"}).success,false);
  assert.equal(updateUserBodySchema.safeParse({name:"test",user_id:"other"}).success,false);
});
