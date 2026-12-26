import { createHmac, randomBytes, randomUUID, timingSafeEqual } from "node:crypto";
import { prisma } from "../../config/database.js";
import { increment, observe } from "../../monitoring/metrics.js";
import { PasswordRecoveryRepository } from "../../repositories/auth/password-recovery.repository.js";
import { AppError, UnauthorizedError } from "../../utils/errors.js";
import { tryNormalizePhoneNumber } from "../phone/normalize-phone.js";

const env = process.env;
const limiter = new PasswordRecoveryRepository();
export function setting(name:string, fallback:number, max:number) {
  const value = Number(env["WHATSAPP_"+name] ?? fallback);
  if (!Number.isSafeInteger(value) || value < 1 || value > max) throw new AppError(503,"Invalid WhatsApp settings","WHATSAPP_UNAVAILABLE");
  return value;
}
export function ready() {
  return env.WHATSAPP_ENABLED==="true" && /^\d+$/.test(env.WHATSAPP_BUSINESS_ACCOUNT_ID??"") &&
    /^\d+$/.test(env.WHATSAPP_PHONE_NUMBER_ID??"") && (env.WHATSAPP_APP_SECRET?.length??0)>=32 &&
    (env.WHATSAPP_WEBHOOK_VERIFY_TOKEN?.length??0)>=32 && (env.WHATSAPP_VERIFICATION_SECRET?.length??0)>=32 &&
    new Set([env.WHATSAPP_APP_SECRET,env.WHATSAPP_VERIFICATION_SECRET,env.WHATSAPP_WEBHOOK_VERIFY_TOKEN]).size===3;
}
export function reverse() {
  if (!ready() || env.WHATSAPP_REVERSE_VERIFICATION_ENABLED!=="true" ||
      env.PHONE_VERIFICATION_PROVIDER!=="whatsapp_reverse" || env.WHATSAPP_BUSINESS_PHONE_NUMBER!=="+201094096834" ||
      (env.NODE_ENV==="production" && env.APP_CHECK_MODE!=="enforce"))
    {
      // Only bounded reasons enter metrics. Keep provider configuration private.
      metric(!ready() ? "webhook_unconfigured" :
        env.WHATSAPP_REVERSE_VERIFICATION_ENABLED !== "true" ? "verification_disabled" :
        env.NODE_ENV === "production" && env.APP_CHECK_MODE !== "enforce" ?
          "attestation_unconfigured" : "provider_unconfigured");
      throw new AppError(503, "WhatsApp verification unavailable", "WHATSAPP_UNAVAILABLE");
    }
}
export const digest = (domain:string,value:string) =>
  createHmac("sha256",env.WHATSAPP_VERIFICATION_SECRET!).update(domain+"\0"+value).digest("hex");
export const equal = (a:string,b:string) => Buffer.byteLength(a)===Buffer.byteLength(b) && timingSafeEqual(Buffer.from(a),Buffer.from(b));
export const metric = (event:string)=>increment("whatsapp_events_total",{event});
export function message(code:string,ar:boolean) {
  return ar ? "مرحبًا يلا خروجة!\n\nأريد تأكيد رقم الهاتف الخاص بي.\n\nكود التحقق: Y5R-"+code+"\n\nقم بتأكيد الطلبات التي بدأتها بنفسك فقط، ولا تشارك هذه الرسالة مع أي شخص آخر."
    : "Hello Yalla 5roga!\n\nI want to verify my phone number.\n\nVerification Code: Y5R-"+code+"\n\nOnly verify requests you personally initiated. Do not forward this message.";
}
export async function createChallenge(input:{phone:string;purpose:string;session:string;language:string},ip:string,actor:string|null) {
  reverse();
  const phone=tryNormalizePhoneNumber(input.phone);
  if (!phone) throw new AppError(400, "Invalid phone number", "INVALID_PHONE");
  setting("VERIFICATION_MAX_ATTEMPTS",5,20);
  const max = setting("VERIFICATION_RATE_LIMIT",5,100);
  try {
    for(const [key,value,count] of [["ip",ip,max*6],["session",input.session,max],["phone",phone,max]] as const)
      await limiter.limit(digest(key,value),count,3600,new Date());
  } catch (error) {
    if (error instanceof AppError && error.statusCode === 429) {
      metric("limited");
      throw new AppError(429, "Too many verification attempts", "VERIFICATION_RATE_LIMITED");
    }
    throw error;
  }
  const code=randomBytes(24).toString("base64url"), id=randomUUID(), credential=randomBytes(32).toString("base64url");
  const expiresAt=new Date(Date.now()+setting("VERIFICATION_EXPIRATION_SECONDS",300,900)*1000);
  await prisma.whatsapp_challenges.create({data:{id,phone,actor,purpose:input.purpose,code_hash:digest("code",code),
    session_hash:digest("session-proof",id+"."+credential),expires_at:expiresAt}});
  metric("created");
  return {id,credential,expiresAt,link:"https://wa.me/201094096834?text="+encodeURIComponent(message(code,input.language==="ar"))};
}
const denied=()=>new UnauthorizedError("Verify your phone again", "VERIFICATION_INVALID");
async function lookup(token:string) {
  reverse();
  if(!/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}\.[\w-]{43}$/.test(token)) throw denied();
  const row=await prisma.whatsapp_challenges.findUnique({where:{id:token.split(".")[0]}});
  if(!row || !equal(row.session_hash,digest("session-proof",token))) throw denied();
  return row;
}
export async function check(token:string,cancel=false){
  const row=await lookup(token);
  if(row.expires_at.getTime()<=Date.now()) return {state:"EXPIRED"};
  if(cancel) {
    const result=await prisma.whatsapp_challenges.updateMany({where:{id:row.id,state:{in:["PENDING","VERIFIED"]}},data:{state:"CANCELLED"}});
    if (!result.count) {
      // A repeated cancel must never overwrite a concurrently consumed proof.
      const current = await lookup(token);
      return {state: current.state};
    }
  }
  if(!cancel && row.state==="PENDING"){
    const detected=digest("phone-required",row.id);
    const accepted=digest("phone-request-accepted",row.id);
    const unavailable=digest("phone-request-unavailable",row.id);
    const events=await prisma.whatsapp_events.findMany({
      where:{event_hash:{in:[detected,accepted,unavailable]}},
      select:{event_hash:true,received_at:true},
    });
    const hidden=events.find(event=>event.event_hash===detected);
    if(hidden){
      const acceptedByMeta = events.some(event => event.event_hash === accepted);
      const timedOut = Date.now() - hidden.received_at.getTime() > 10000;
      const requestUnavailable = timedOut ||
        events.some(event => event.event_hash === unavailable);
      let phoneShareRequest: "PENDING" | "ACCEPTED" | "UNAVAILABLE" = "PENDING";
      if (acceptedByMeta) phoneShareRequest = "ACCEPTED";
      else if (requestUnavailable) phoneShareRequest = "UNAVAILABLE";
      return {state:"PENDING",phoneRequired:true,phoneShareRequest};
    }
  }
  return {state:cancel?"CANCELLED":row.state};
}
export async function consume(token:string,purpose:string,actor:string|null,phone?:string){
  const row=await lookup(token);
  if(row.purpose!==purpose || row.actor!==actor || (phone && phone!==row.phone) || row.state!=="VERIFIED")throw denied();
  const changed=await prisma.$executeRaw`UPDATE whatsapp_challenges SET state='CONSUMED'
    WHERE id=${row.id}::uuid AND state='VERIFIED' AND expires_at>clock_timestamp()`;
  if(changed!==1)throw denied();
  metric("consumed");
  observe("whatsapp_completion_seconds",(Date.now()-row.created_at.getTime())/1000);
  return {phone:row.phone,authTime:Math.floor(row.verified_at!.getTime()/1000)};
}
export async function cleanupWhatsApp(){
  const cutoff=new Date(Date.now()-90*86400000);
  await prisma.whatsapp_dispatch.deleteMany({where:{next_at:{lt:cutoff},OR:[{reserved_at:null},{reserved_at:{lt:cutoff}}]}});
  await prisma.whatsapp_consent.deleteMany({where:{valid_until:{gt:new Date(0),lt:cutoff}}});
  const expired=await prisma.whatsapp_challenges.deleteMany({where:{expires_at:{lte:new Date()},state:{in:["PENDING","VERIFIED"]}}});
  if(expired.count)increment("whatsapp_expired_total",{},expired.count);
  await prisma.whatsapp_challenges.deleteMany({where:{expires_at:{lt:new Date(Date.now()-86400000)}}});
  await prisma.whatsapp_events.deleteMany({where:{received_at:{lt:new Date(Date.now()-8*86400000)}}});
}
