import {requestPhoneShare} from "./phone-share.js";
import {createHmac} from "node:crypto";
import {z} from "zod";
import {prisma} from "../../config/database.js";
import {tryNormalizePhoneNumber} from "../phone/normalize-phone.js";
import {digest,equal,message,metric,setting,reverse} from "./verification.js";

export function signed(raw:Buffer,signature:string,secret:string) {
  return /^sha256=[a-f0-9]{64}$/.test(signature) && equal(signature,"sha256="+createHmac("sha256",secret).update(raw).digest("hex"));
}
const id=z.string().min(1).max(512);
const payload=z.object({object:z.literal("whatsapp_business_account"),entry:z.array(z.object({
  id,changes:z.array(z.object({field:z.string(),value:z.unknown()}))
}))});
const messages=z.object({
  messaging_product:z.literal("whatsapp"),metadata:z.object({phone_number_id:id}),
  contacts:z.array(z.object({wa_id:z.string().nullish(),user_id:z.string().nullish()})).optional(),
  messages:z.array(z.object({id,type:z.string(),timestamp:z.string().optional(),from:z.string().nullish(),from_user_id:z.string().nullish(),
    text:z.object({body:z.string()}).optional()})).default([]),
  statuses:z.array(z.object({id,status:z.string(),biz_opaque_callback_data:z.string().optional()})).default([])
});
const statuses=["sending","sent","failed","delivered","read"];
export async function receive(raw:Buffer) {
  let input:unknown;
  try{input=JSON.parse(raw.toString("utf8"))}catch{return 400}
  const body=payload.safeParse(input);
  if(!body.success)return 400;
  const batches=[];
  for(const entry of body.data.entry){
    if(entry.id!==process.env.WHATSAPP_BUSINESS_ACCOUNT_ID){
      metric("account_mismatch");
      return 403;
    }
    for(const change of entry.changes){
      if(change.field!=="messages")continue;
      const result=messages.safeParse(change.value);
      if(!result.success)return 400;
      if(result.data.metadata.phone_number_id!==process.env.WHATSAPP_PHONE_NUMBER_ID){
        metric("destination_mismatch");
        return 403;
      }
      batches.push(result.data);
    }
  }
  for(const batch of batches){
    // Count only fully validated deliveries. Never label metrics with provider or sender IDs.
    if(batch.messages.length)metric("messages_received");
    for(const item of batch.messages){
      if(item.type==="text" && !item.from && item.from_user_id &&
        batch.contacts?.some(c=>!c.wa_id && c.user_id===item.from_user_id)){
        metric("scoped_sender");
        await requestPhoneShare(item.from_user_id,item.text?.body?.trim()??"",item.timestamp);
        continue;
      }
      if(item.type!=="text" || !item.from || !/^[1-9]\d{6,14}$/.test(item.from))continue;
      const phone=tryNormalizePhoneNumber("+"+item.from);
      if(!phone || phone!=="+"+item.from || !batch.contacts?.some(c=>c.wa_id===item.from &&
        (!item.from_user_id || item.from_user_id===c.user_id))){
        metric("sender_mismatch");
        continue;
      }
      metric("phone_sender");
      const text=item.text?.body?.trim()??"";
      const code=/Y5R-([\w-]{32})/.exec(text)?.[1];
      if(!code && process.env.WHATSAPP_INVITATIONS_ENABLED!=="true" && !/^(stop|unsubscribe|cancel|إلغاء|الغاء|توقف|إيقاف)$/i.test(text))continue;
      const stop=/^(stop|unsubscribe|cancel|إلغاء|الغاء|توقف|إيقاف)$/i.test(text);
      const optIn=["I agree to receive group, outing and event invitations from Yalla 5roga on WhatsApp","أوافق على استلام دعوات المجموعات والخروجات والمناسبات من يلا خروجة عبر واتساب"].indexOf(text);
      if(optIn<0 && !stop && (!code || (message(code,false)!==text && message(code,true)!==text)))continue;
      await prisma.$transaction(async tx=>{
        const added=await tx.whatsapp_events.createMany({data:[{event_hash:digest("in",item.id)}],skipDuplicates:true});
        if(!added.count){metric("duplicate");return}
        if(optIn>=0){
          const age=Date.now()-Number(item.timestamp)*1000;
          if(!Number.isFinite(age)||age < -60000||age > 300000)return;
          const phone_hash=digest("consent",phone);
          // A delayed opt-in must never override a later STOP. Require manual re-enrollment after revocation.
          await tx.whatsapp_consent.createMany({data:[{phone_hash,language:optIn?"ar":"en",evidence:"invites-v1:"+digest("in",item.id),
            valid_until:new Date(Date.now()+90*86400000)}],skipDuplicates:true});
          return;
        }
        if(stop){
          const phone_hash=digest("consent",phone);
          await tx.whatsapp_consent.upsert({where:{phone_hash},create:{phone_hash,valid_until:new Date(0)},
            update:{valid_until:new Date(0),updated_at:new Date(),evidence:null}});
          metric("opt_out");return;
        }
        try{reverse()}catch{return}
        metric("incoming");
        const limit=setting("VERIFICATION_MAX_ATTEMPTS",5,20);
        const changed=await tx.$queryRaw<{state:string}[]>`UPDATE whatsapp_challenges
          SET attempts=attempts+1, state=CASE WHEN phone=${phone} THEN 'VERIFIED'
          WHEN attempts+1>=${limit} THEN 'FAILED' ELSE 'PENDING' END,
          verified_at=CASE WHEN phone=${phone} THEN clock_timestamp() ELSE NULL END
          WHERE code_hash=${digest("code",code!)} AND state='PENDING' AND expires_at>clock_timestamp()
          AND attempts<${limit} RETURNING state`;
        metric(changed[0]?.state==="VERIFIED"?"verified":"rejected");
      });
    }
    for(const s of batch.statuses){
      const rank=statuses.indexOf(s.status);
      if(rank<1)continue;
      await prisma.$transaction(async tx=>{
        const callback=z.string().uuid().safeParse(s.biz_opaque_callback_data);
        if(callback.success)await tx.whatsapp_dispatch.updateMany({where:{invitation_id:callback.data,
          provider_id:null,state:{in:["unknown","sending"]}},data:{provider_id:s.id,state:"sending"}});
        const row=await tx.whatsapp_dispatch.findUnique({where:{provider_id:s.id}});
        if(!row)return;
        const added=await tx.whatsapp_events.createMany({data:[{event_hash:digest(s.status,s.id)}],skipDuplicates:true});
        if(!added.count){metric("duplicate");return}
        const result=await tx.whatsapp_dispatch.updateMany({where:{provider_id:s.id,state:{in:statuses.slice(0,rank)}},data:{state:s.status}});
        if(result.count)metric("invitation_"+s.status);
      });
    }
  }
  return 200;
}
