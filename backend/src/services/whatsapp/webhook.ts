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
});
export async function receive(raw:Buffer) {
  let input:unknown;
  try{input=JSON.parse(raw.toString("utf8"))}catch{return 400}
  const body=payload.safeParse(input);
  if(!body.success)return 400;
  const batches=[];
  for(const entry of body.data.entry){
    if(entry.id!==process.env.WHATSAPP_BUSINESS_ACCOUNT_ID)return 403;
    for(const change of entry.changes){
      if(change.field!=="messages")continue;
      const result=messages.safeParse(change.value);
      if(!result.success)return 400;
      if(result.data.metadata.phone_number_id!==process.env.WHATSAPP_PHONE_NUMBER_ID)return 403;
      batches.push(result.data);
    }
  }
  for(const batch of batches){
    for(const item of batch.messages){
      if(item.type==="text" && !item.from && item.from_user_id &&
        batch.contacts?.some(c=>!c.wa_id && c.user_id===item.from_user_id)){
        await requestPhoneShare(item.from_user_id,item.text?.body?.trim()??"",item.timestamp);
        continue;
      }
      if(item.type!=="text" || !item.from || !/^[1-9]\d{6,14}$/.test(item.from))continue;
      const phone=tryNormalizePhoneNumber("+"+item.from);
      if(!phone || phone!=="+"+item.from || !batch.contacts?.some(c=>c.wa_id===item.from &&
        (!item.from_user_id || item.from_user_id===c.user_id)))continue;
      const text=item.text?.body?.trim()??"";
      const code=/Y5R-([\w-]{32})/.exec(text)?.[1];
      if(!code || (message(code,false)!==text && message(code,true)!==text))continue;
      await prisma.$transaction(async tx=>{
        const added=await tx.whatsapp_events.createMany({data:[{event_hash:digest("in",item.id)}],skipDuplicates:true});
        if(!added.count){metric("duplicate");return}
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
  }
  return 200;
}
