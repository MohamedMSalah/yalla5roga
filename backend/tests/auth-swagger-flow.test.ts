import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { createHmac, randomBytes, randomInt, randomUUID } from "node:crypto";
import { test } from "node:test";
import { initializeApp, deleteApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { withApi, responseAssertion, type OpenApi } from "./support/http-fixture.js";

test("Swagger signup, password change and recovery use independent signed phone proofs",
  { skip: !isolatedDatabase, timeout: 60000 }, async t => {
    const secret = () => randomBytes(32).toString("hex");
    const uid = randomUUID(), phone = "+2010" + randomInt(10000000, 99999999);
    const projectId = "demo-yalla-auth-flow";
    const signing = secret();
    Object.assign(process.env, {
      FIREBASE_PROJECT_ID: projectId, FIREBASE_API_KEY: "offline-key",
      WHATSAPP_ENABLED: "true", WHATSAPP_BUSINESS_ACCOUNT_ID: "1001", WHATSAPP_PHONE_NUMBER_ID: "2002",
      WHATSAPP_REVERSE_VERIFICATION_ENABLED: "true", PHONE_VERIFICATION_PROVIDER: "whatsapp_reverse",
      WHATSAPP_BUSINESS_PHONE_NUMBER:"+201094096834",
      WHATSAPP_VERIFICATION_SECRET: secret(), WHATSAPP_WEBHOOK_VERIFY_TOKEN: secret(), WHATSAPP_APP_SECRET: signing,
    });
    const firebase = initializeApp({ projectId });
    const auth = getAuth(firebase);
    let origin = '';
    const network = globalThis.fetch;
    t.mock.method(globalThis, "fetch", async (input: string, init?: RequestInit) => {
      if (origin && String(input).startsWith(origin + "/")) return network(input, init);
      const url = new URL(String(input));
      assert.ok(url.hostname === "identitytoolkit.googleapis.com");
      const body = JSON.parse(String(init?.body));
      if (url.pathname.endsWith("accounts:signInWithCustomToken")) {
        assert.ok(body.token === custom);
        return Response.json({ localId:uid, idToken:token, refreshToken:secret(), expiresIn:"3600" });
      }
      assert.ok(url.pathname.endsWith("accounts:lookup") && body.idToken === token);
      return Response.json({ users:[{ localId:uid }] });
    });
    const { default: app } = await import("../src/app.js");
    const { prisma } = await import("../src/config/database.js");
    let registered = false;
    const user = { uid, phoneNumber: phone, disabled: false };
    const custom = secret(), token = secret();
    t.mock.method(auth, "getUserByPhoneNumber", async (number: string) => {
      if (number !== phone || !registered) throw Object.assign(new Error("Missing fixture"), {code:"auth/user-not-found"});
      return user;
    });
    t.mock.method(auth, "getUser", async (id: string) => { assert.ok(id === uid); return user; });
    t.mock.method(auth, "createUser", async (input: {phoneNumber:string}) => {
      assert.ok(!registered && input.phoneNumber === phone);
      registered = true;
      return user;
    });
    t.mock.method(auth, "createCustomToken", async (id: string) => { assert.ok(id === uid); return custom; });
    t.mock.method(auth, "verifyIdToken", async (id: string) => {
      assert.ok(id === token);
      return {uid, firebase:{sign_in_provider:"custom"}};
    });
    t.after(async () => {
      await prisma.whatsapp_challenges.deleteMany({ where: { phone } });
      await prisma.users.deleteMany({ where:{ id:uid } });
      await deleteApp(firebase);
      await prisma.$disconnect();
    });
    await withApi(app, async base => {
      origin = base;
      const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as OpenApi;
      async function post(path: string, body: object, status = 200, authenticated = false) {
        const raw = JSON.stringify(body);
        const hook = path === "/webhooks/whatsapp";
        const response = await fetch(base + path, {method:"POST", body:raw, headers:{
          "Content-Type":"application/json",
          ...(authenticated && {Authorization:"Bearer " + token}),
          ...(hook && {"x-hub-signature-256":"sha256=" + createHmac("sha256", signing).update(raw).digest("hex")}),
        }});
        assert.equal(response.status,status,path);
        if (hook) return response.text();
        const payload = await response.json();
        responseAssertion(spec,spec.paths[path]!.post!,status,"application/json",payload);
        return payload.data;
      }
      async function proof(purpose: string) {
        const a = await post("/api/auth/whatsapp",{phone,session:secret(),purpose,language:"en"},201);
        const from = phone.slice(1);
        await post("/webhooks/whatsapp", {object:"whatsapp_business_account",entry:[{id:"1001",changes:[{
          field:"messages",value:{messaging_product:"whatsapp",metadata:{phone_number_id:"2002"},
            contacts:[{wa_id:from}],messages:[{id:randomUUID(),type:"text",from,
              timestamp:String(Math.floor(Date.now()/1000)),text:{body:new URL(a.link).searchParams.get("text")}}]},
        }]}]});
        return a.id + "." + a.credential;
      }
      const password = secret(), changed = secret(), updated = "Aa1!" + secret();
      const signup = await post("/api/auth/signup",{phone,password,name:"Fixture",phoneVerificationToken:await proof("signup")},201);
      assert.ok(signup.uid === uid);
      await post("/api/auth/login",{phone,password});
      await post("/api/auth/verify-password",{password},200,true);
      await post("/api/auth/change-password",{currentPassword:password,newPassword:changed},200,true);
      await post("/api/auth/login",{phone,password},401);
      const {requestToken} = await post("/api/auth/recovery/start",{phone});
      const {resetToken} = await post("/api/auth/recovery/verify",{requestToken,phoneVerificationToken:await proof("recovery")});
      const reset = {resetToken,newPassword:updated,confirmPassword:updated};
      await post("/api/auth/recovery/reset",reset);
      await post("/api/auth/recovery/reset",reset,401);
      await post("/api/auth/login",{phone,password:updated});
    });
  });
