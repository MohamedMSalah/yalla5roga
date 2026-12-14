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
 await post("receiveWhatsApp",event(undefined,undefined,"invalid"));
 await post("checkWhatsApp",{...key,credential:"x".repeat(43)},401);
 assert.equal(await status(),"PENDING");await assert.rejects(consume(token,"signup",null));
 const duplicate=event();await Promise.all([duplicate,duplicate,event()].map(e=>post("receiveWhatsApp",e)));
 assert.equal(await status(),"VERIFIED");await assert.rejects(consume(token,"recovery",null));
 const results=await Promise.allSettled([consume(token,"signup",null,phone),consume(token,"signup",null,phone)]);
 assert.equal(results.filter(r=>r.status==="fulfilled").length,1);
 await post("receiveWhatsApp",event());assert.equal(await status(),"CONSUMED");
 const b=await start("ar");assert.ok(new URL(b.link).searchParams.get("text")!.startsWith("مرحبًا"));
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
});
