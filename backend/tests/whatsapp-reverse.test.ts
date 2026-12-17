import {isolatedDatabase} from "./support/isolated-database.js";
import {test} from "node:test";
import assert from "node:assert/strict";
import {createHmac,randomBytes,randomInt,randomUUID} from "node:crypto";
import {once} from "node:events";
import {signed} from "../src/services/whatsapp/webhook.js";

test("signature uses exact bytes",()=>{
 const bytes=Buffer.from('{"entry": []}');
 const signature="sha256="+createHmac("sha256","fixture").update(bytes).digest("hex");
 assert.ok(signed(bytes,signature,"fixture"));
 assert.ok(!signed(Buffer.from('{"entry":[]}'),signature,"fixture"));
});
test("unconfigured webhook fails closed with documented 503", async t => {
  const {default: app} = await import("../src/app.js");
  const {swaggerSpec} = await import("../src/config/swagger.js");
  const server = app.listen(0, "127.0.0.1");
  t.after(() => { server.close(); });
  await once(server, "listening");
  const address = server.address();
  assert.ok(address && typeof address !== "string");
  const path = "/webhooks/whatsapp";
  const response = await fetch("http://127.0.0.1:" + address.port + path, {method:"POST"});
  assert.equal(response.status, 503);
  const spec = swaggerSpec as {paths: Record<string, {post:{responses:Record<string,unknown>}}>};
  assert.ok(spec.paths[path].post.responses["503"]);
});
test("WhatsApp Swagger HTTP and Postgres single-use proof",{skip:!isolatedDatabase},async t=>{
 const secret=()=>randomBytes(32).toString("hex");
 Object.assign(process.env,{WHATSAPP_ENABLED:"true",WHATSAPP_BUSINESS_ACCOUNT_ID:"1001",WHATSAPP_PHONE_NUMBER_ID:"2002",
 WHATSAPP_REVERSE_VERIFICATION_ENABLED:"true",PHONE_VERIFICATION_PROVIDER:"whatsapp_reverse",WHATSAPP_BUSINESS_PHONE_NUMBER:"+201094096834",
 WHATSAPP_VERIFICATION_SECRET:secret(),WHATSAPP_WEBHOOK_VERIFY_TOKEN:secret(),WHATSAPP_APP_SECRET:secret()});
 const {default:app}=await import("../src/app.js");
 const {prisma}=await import("../src/config/database.js");
 const {consume}=await import("../src/services/whatsapp/verification.js");
 const {swaggerSpec}=await import("../src/config/swagger.js");
 const server=app.listen(0,"127.0.0.1");await once(server,"listening");
 const addr=server.address();assert.ok(addr&&typeof addr!=="string");
 const base="http://127.0.0.1:"+addr.port;
 const phone="+2010"+randomInt(10000000,99999999),session=secret();
 t.after(async()=>{server.close();await prisma.whatsapp_challenges.deleteMany({where:{phone}});await prisma.$disconnect()});
 const paths=(swaggerSpec as {paths:Record<string,{post?:{operationId:string}}>}).paths;
 function path(op:string){const route=Object.keys(paths).find(p=>paths[p].post?.operationId===op);assert.ok(route,op);return base+route}
 const post=async(op:string,data:unknown,status=200,sign=true)=>{
 const body=JSON.stringify(data);
 const headers:Record<string,string>={"content-type":"application/json"};
 if(sign)headers["x-hub-signature-256"]="sha256="+createHmac("sha256",process.env.WHATSAPP_APP_SECRET!).update(body).digest("hex");
 const response=await fetch(path(op),{method:"POST",headers,body});
 assert.equal(response.status,status,op);
 if(op!=="receiveWhatsApp")return (await response.json()).data;
 };
 const hook=path("receiveWhatsApp");
 const get=await fetch(hook+"?hub.mode=subscribe&hub.challenge=123&hub.verify_token="+process.env.WHATSAPP_WEBHOOK_VERIFY_TOKEN);
 assert.equal(await get.text(),"123");
 assert.equal((await fetch(hook+"?hub.mode=subscribe&hub.verify_token=bad&hub.challenge=x")).status,403);
 const start=(language="en",status=201)=>post("startWhatsApp",{phone,session,purpose:"signup",language},status);
 const a=await start();
 const key={id:a.id,credential:a.credential},token=a.id+"."+a.credential;
 const url=new URL(a.link),text=url.searchParams.get("text")!;
 assert.equal(url.origin+url.pathname,"https://wa.me/201094096834");
 assert.ok(/^Hello Yalla 5roga!\n\nI want to verify my phone number\.\n\nVerification Code: Y5R-[\w-]{32}\n\nOnly verify requests you personally initiated\. Do not forward this message\.$/.test(text));
 assert.ok(!text.includes(a.credential));
 const event=(from=phone.slice(1),dest="2002",body=text)=>({object:"whatsapp_business_account",entry:[{id:"1001",changes:[{field:"messages",value:{messaging_product:"whatsapp",metadata:{phone_number_id:dest},contacts:[{wa_id:from}],messages:[{id:randomUUID(),type:"text",timestamp:String(Math.floor(Date.now()/1000)),from,text:{body}}]}}]}]});
 const status=async()=> (await post("checkWhatsApp",key)).state;
 await post("receiveWhatsApp",event(),403,false);
 await post("receiveWhatsApp",event(undefined,"invalid"),403);
 await post("receiveWhatsApp",event("201100123456"));
 await post("receiveWhatsApp",event("EG.1234"));
 const hidden=event();
 const hiddenValue=hidden.entry[0].changes[0].value;
 const scoped="EG.12345678901234567890";
 Object.assign(hiddenValue.messages[0],{from:undefined,from_user_id:scoped});
 Object.assign(hiddenValue.contacts[0],{wa_id:undefined,user_id:"EG.other"});
 await post("receiveWhatsApp",hidden);
 assert.deepEqual(await post("checkWhatsApp",key),{state:"PENDING"});
 Object.assign(hiddenValue.contacts[0],{user_id:scoped});
 const share={...hiddenValue.messages[0],type:"contacts",contacts:[{phones:[{phone}]}]};
 await post("receiveWhatsApp",{...hidden,entry:[{id:"1001",changes:[{field:"messages",value:{...hiddenValue,messages:[share]}}]}]});
 assert.deepEqual(await post("checkWhatsApp",key),{state:"PENDING"});
 const originalFetch=globalThis.fetch;
 const requests:unknown[]=[];
 Object.assign(process.env,{WHATSAPP_CONTACT_REQUESTS_ENABLED:"true",WHATSAPP_GRAPH_API_VERSION:"v27.0",WHATSAPP_ACCESS_TOKEN:secret()});
 globalThis.fetch=async(url,options)=>{
   if(String(url).startsWith(base+"/"))return originalFetch(url,options);
   requests.push({url:String(url),body:JSON.parse(String(options?.body))});
   return Response.json({error:{code:10}},{status:403});
 };
 try{
   await Promise.all([post("receiveWhatsApp",hidden),post("receiveWhatsApp",hidden)]);
 }finally{
   globalThis.fetch=originalFetch;
   delete process.env.WHATSAPP_CONTACT_REQUESTS_ENABLED;
   delete process.env.WHATSAPP_ACCESS_TOKEN;
   delete process.env.WHATSAPP_GRAPH_API_VERSION;
 }
 assert.equal(requests.length,1);
 const reply=requests[0] as {url:string,body:{recipient:string,interactive:{type:string}}};
 assert.equal(reply.url,"https://graph.facebook.com/v27.0/2002/messages");
 assert.equal(reply.body.recipient,scoped);
 assert.equal(reply.body.interactive.type,"request_contact_info");
 assert.ok(!JSON.stringify(reply).includes(phone.slice(1)));
 assert.ok(!JSON.stringify(reply).includes("Y5R-"));
 assert.deepEqual(await post("checkWhatsApp",key),{state:"PENDING",phoneRequired:true,phoneShareRequest:"UNAVAILABLE"});
 await assert.rejects(consume(token,"signup",null));
 await post("receiveWhatsApp",event(undefined,undefined,"invalid"));
 await post("checkWhatsApp",{...key,credential:"x".repeat(43)},401);
 assert.equal(await status(),"PENDING");await assert.rejects(consume(token,"signup",null));
 const duplicate=event();await Promise.all([duplicate,duplicate,event()].map(e=>post("receiveWhatsApp",e)));
 assert.equal(await status(),"VERIFIED");await assert.rejects(consume(token,"recovery",null));
 const results=await Promise.allSettled([consume(token,"signup",null,phone),consume(token,"signup",null,phone)]);
 assert.equal(results.filter(r=>r.status==="fulfilled").length,1);
 await post("receiveWhatsApp",event());assert.equal(await status(),"CONSUMED");
 const b=await start("ar");
 const arabicText=new URL(b.link).searchParams.get("text")!;
 assert.ok(arabicText.startsWith("مرحبًا"));
 const bKey={id:b.id,credential:b.credential};
 const longScopedId="EG."+"a".repeat(128);
 const bEvent=event(undefined,undefined,arabicText);
 const bValue=bEvent.entry[0].changes[0].value;
 Object.assign(bValue.contacts[0],{wa_id:undefined,user_id:longScopedId});
 Object.assign(bValue.messages[0],{from:undefined,from_user_id:longScopedId});
 Object.assign(process.env,{WHATSAPP_CONTACT_REQUESTS_ENABLED:"true",WHATSAPP_GRAPH_API_VERSION:"v27.0",WHATSAPP_ACCESS_TOKEN:secret()});
 globalThis.fetch=async(url,options)=>{
   if(String(url).startsWith(base+"/"))return originalFetch(url,options);
   return Response.json({messages:[{id:"wamid.fixture"}]});
 };
 try{
   await post("receiveWhatsApp",bEvent);
 }finally{
   globalThis.fetch=originalFetch;
   delete process.env.WHATSAPP_CONTACT_REQUESTS_ENABLED;
   delete process.env.WHATSAPP_ACCESS_TOKEN;
   delete process.env.WHATSAPP_GRAPH_API_VERSION;
 }
 assert.deepEqual(await post("checkWhatsApp",bKey),{state:"PENDING",phoneRequired:true,phoneShareRequest:"ACCEPTED"});
 const shared=event(undefined,undefined,arabicText);
 const sharedValue=shared.entry[0].changes[0].value;
 Object.assign(sharedValue.contacts[0],{user_id:longScopedId});
 Object.assign(sharedValue.messages[0],{type:"contacts",from_user_id:longScopedId,
   contacts:[{origin:"contact_request",phones:[{phone,wa_id:phone.slice(1)}]}]});
 await post("receiveWhatsApp",shared);
 assert.equal((await post("checkWhatsApp",bKey)).state,"PENDING");
 await assert.rejects(consume(b.id+"."+b.credential,"signup",null));
 await post("cancelWhatsApp",{id:b.id,credential:b.credential});
 await post("receiveWhatsApp",event(undefined,undefined,new URL(b.link).searchParams.get("text")!));
 await assert.rejects(consume(b.id+"."+b.credential,"signup",null));
 const c=await start();
 await prisma.whatsapp_challenges.update({where:{id:c.id},data:{created_at:new Date(Date.now()-5000),expires_at:new Date(Date.now()-1000)}});
 await post("receiveWhatsApp",event(undefined,undefined,new URL(c.link).searchParams.get("text")!));
 assert.equal((await post("checkWhatsApp",{id:c.id,credential:c.credential})).state,"EXPIRED");
 await start();await start();await start("en",429);
 const operator=process.env.MONITORING_TOKEN=secret();
 const diagnostics=base+"/monitoring/whatsapp";
 assert.equal((await fetch(diagnostics)).status,401);
 const inspect=async(s="")=>(await (await fetch(diagnostics+s,{headers:{authorization:"Bearer "+operator}})).json()).data;
 assert.equal((await inspect()).verificationConfigured,true);
 for(const purpose of ["delete","change"]){
   await post("startWhatsApp",{phone,session,purpose},401);
 }
 const {createChallenge,message}=await import("../src/services/whatsapp/verification.js");
 const another="+2012"+randomInt(10000000,99999999);
 const actor=randomUUID();
 try{
   const challenge=await createChallenge({phone:another,purpose:"change",language:"ar",session:secret()},"local",actor);
   const body=new URL(challenge.link).searchParams.get("text")!;
   const binding=challenge.id+"."+challenge.credential;
   await post("receiveWhatsApp",event(another.slice(1),"2002",body));
   await assert.rejects(consume(binding,"change",randomUUID()));
   await assert.rejects(consume(binding,"delete",actor));
   assert.equal((await consume(binding,"change",actor)).phone,another);
   const failed=await createChallenge({phone:another,purpose:"signup",language:"en",session:secret()},"local",null);
   const invalidText=new URL(failed.link).searchParams.get("text")!;
   assert.equal(message(invalidText.match(/Y5R-([\w-]{32})/)![1],false),invalidText);
   for(let i=0;i<5;i++)await post("receiveWhatsApp",event(phone.slice(1),"2002",invalidText));
   await post("receiveWhatsApp",event(another.slice(1),"2002",invalidText));
   assert.equal((await post("checkWhatsApp",{id:failed.id,credential:failed.credential})).state,"FAILED");
   await assert.rejects(consume(failed.id+"."+failed.credential,"signup",null));
 }finally{await prisma.whatsapp_challenges.deleteMany({where:{phone:another}})}
 const {GroupDatasource}=await import("../src/datasources/groups/group.datasource.js");
 const {enqueueInvitation,dispatchOne}=await import("../src/services/whatsapp/invitations.js");
 const {digest}=await import("../src/services/whatsapp/verification.js");
 const owner=randomUUID(),phone_hash=digest("consent",phone);
 Object.assign(process.env,{WHATSAPP_INVITATIONS_ENABLED:"true",WHATSAPP_GRAPH_API_VERSION:"v27.0",
 WHATSAPP_ACCESS_TOKEN:secret(),WHATSAPP_GROUP_INVITATION_TEMPLATE:"group_invite",WHATSAPP_INVITATION_UNIT_MICROS:"5000",
 WHATSAPP_DAILY_MESSAGE_BUDGET:"1",WHATSAPP_MONTHLY_MESSAGE_BUDGET:"1",INVITE_DEEP_LINK_BASE:"https://example.org"});
 await prisma.users.create({data:{id:owner,name:"Test",phone:"+2012"+randomInt(10000000,99999999)}});
 const ids:string[]=[];
 try{
 const invite=async()=>{
 const group=await new GroupDatasource().create({name:"Test",created_by:owner});
 const {id}=await prisma.group_invitations.create({data:{group_id:group.id,invited_by_user_id:owner,invited_phone:phone,status:"pending",expires_at:new Date(Date.now()+600000)}});
 ids.push(id);
 await enqueueInvitation(prisma,id,"group",phone);
 return id;
 };
 const first=await invite();
 assert.equal(await prisma.whatsapp_dispatch.count({where:{invitation_id:first}}),0);
 await post("receiveWhatsApp",event(undefined,undefined,"I agree to receive group, outing and event invitations from Yalla 5roga on WhatsApp"));
 const id=await invite();
 const native=globalThis.fetch;
 let sent=0,approved=false;
 const providerId=randomUUID();
 t.mock.method(globalThis,"fetch",async(input:string,options?:RequestInit)=>{
 if(input.startsWith(base+"/"))return native(input,options);
 assert.ok(input.startsWith("https://graph.facebook.com/"));
 if(options?.method==="POST"){
 sent++;return Response.json({messages:[{id:providerId}]});
 }
 return Response.json({data:[{name:"group_invite",status:approved?"APPROVED":"PENDING",language:"en",category:"MARKETING",components:[{type:"BODY",text:"{{1}} invites you to {{2}} via {{3}}"}]}]});
 });
 const state=async(i:string)=>(await inspect("?invitationId="+i)).state;
 // Newly queued rows use PostgreSQL now(). Worker wall clock skew must not
 // postpone an immediately eligible row or skip the template check.
 t.mock.timers.enable({apis:["Date"],now:Date.now()-10_000});
 try { await dispatchOne(); } finally { t.mock.timers.reset(); }
 assert.equal(await state(id),"unapproved");
 approved=true;
 const active=await invite();
 await Promise.all([dispatchOne(),dispatchOne()]);
 assert.equal(await state(active),"sent");assert.equal(sent,1);
 const delivery={object:"whatsapp_business_account",entry:[{id:"1001",changes:[{field:"messages",value:{messaging_product:"whatsapp",metadata:{phone_number_id:"2002"},statuses:[{id:providerId,status:"delivered"},{id:providerId,status:"sent"}]}}]}]};
 await post("receiveWhatsApp",delivery);assert.equal(await state(active),"delivered");
 assert.equal((await inspect()).day.estimatedMicros,5000);
 const limited=await invite();await dispatchOne();assert.equal(await state(limited),"budget_limit");
 const stopped=await invite();await post("receiveWhatsApp",event(undefined,undefined,"STOP"));
 await dispatchOne();assert.equal(await state(stopped),"opted_out");assert.equal(sent,1);
 }finally{
 await prisma.whatsapp_dispatch.deleteMany({where:{invitation_id:{in:ids}}});
 await prisma.whatsapp_consent.deleteMany({where:{phone_hash}});
 await prisma.groups.deleteMany({where:{owner_id:owner}});
 await prisma.users.deleteMany({where:{id:owner}});
 }
});
