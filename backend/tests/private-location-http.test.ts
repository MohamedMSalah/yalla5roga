import test from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import express from "express";
import { createAuthMiddleware } from "../src/middleware/auth.middleware.js";
import { errorMiddleware } from "../src/middleware/error.middleware.js";
import locations from "../src/routes/users/user.saved-location.routes.js";
import { prisma } from "../src/config/database.js";
import { swaggerSpec } from "../src/config/swagger.js";
import { UnauthorizedError } from "../src/utils/errors.js";

test("saved location uses the same owner projection and response for absent and invisible items", async t => {
  const id = randomUUID();
  const real = prisma.$transaction;
  t.after(() => { prisma.$transaction = real; });
  prisma.$transaction = (async run => {
    let actor: string | undefined;
    return run({
      $queryRaw: async (_sql: unknown, uid: string) => { actor = uid; return []; },
      saved_locations: {
        findUnique: async ({where,select}: any) => {
          const scope = where.user_id_id;
          assert.equal(actor,scope.user_id);
          assert.equal(select.user_id,undefined);
          if (actor !== "owner" || scope.id !== id) return null;
          return { id, name:"Private fixture", preferred_transport_mode:null,
            saved_location_group_permissions_via_saved_location_id:[],
            _count:{default_starting_locations_via_user_id_saved_location_id:0} };
        },
      },
    });
  }) as typeof real;
  const app = express();
  app.get("/api-docs/openapi.json", (_req,res)=>{res.json(swaggerSpec);});
  app.use("/api/users",createAuthMiddleware(async token=>{
    if (!["owner","outsider"].includes(token)) throw new UnauthorizedError();
    return {uid:token};
  }),locations);
  app.use(errorMiddleware);
  const server = app.listen(0,"127.0.0.1");
  t.after(()=>{server.closeAllConnections();server.close();});
  await once(server,"listening");
  const address = server.address();
  assert.ok(address && typeof address !== "string");
  const base = "http://127.0.0.1:" + address.port;
  const spec = await (await fetch(base+"/api-docs/openapi.json")).json() as any;
  const path = "/api/users/cuser/locations/{locationId}";
  assert.ok(spec.paths[path].get);
  const call = async (uid: string, key: string) => {
    const response = await fetch(base+path.replace("{locationId}",key),{headers:{authorization:"Bearer "+uid}});
    return { status:response.status, cache:response.headers.get("cache-control"),
      contentType:response.headers.get("content-type"), body:await response.json() };
  };
  const owner = await call("owner",id);
  assert.equal(owner.status,200);
  assert.equal(owner.cache,"private, no-store");
  const hidden = await call("outsider",id);
  assert.equal(hidden.status,404);
  assert.deepEqual(hidden,await call("outsider",randomUUID()));
  assert.equal((await call("disabled",id)).status,401);
});
