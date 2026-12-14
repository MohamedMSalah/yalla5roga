import {prisma} from "../../config/database.js";
import {digest,message,metric,reverse} from "./verification.js";

// A business-scoped ID can route a reply. It can never prove phone ownership.
export async function requestPhoneShare(user:string, text:string, timestamp?:string) {
  const code=/Y5R-([\w-]{32})/.exec(text)?.[1];
  const age=Date.now()-Number(timestamp)*1000;
  if(!code || !Number.isFinite(age) || age < -60000 || age>300000 ||
     !/^[A-Z]{2}\.[A-Za-z0-9]{1,128}$/.test(user))return;
  const ar=text===message(code,true);
  if(!ar && text!==message(code,false))return;
  try{reverse()}catch{return}
  const row=await prisma.whatsapp_challenges.findUnique({where:{code_hash:digest("code",code)},
    select:{id:true,state:true,created_at:true,expires_at:true}});
  if(!row || row.state!=="PENDING" || row.expires_at.getTime()<=Date.now() ||
    Number(timestamp)*1000<row.created_at.getTime()-60000)return;
  // Reserve one request per challenge, including concurrent deliveries and retries.
  const marker=await prisma.whatsapp_events.createMany({data:[{
    event_hash:digest("phone-required",row.id)
  }],skipDuplicates:true});
  if(!marker.count)return;
  metric("phone_required");
  const {WHATSAPP_CONTACT_REQUESTS_ENABLED:enabled,WHATSAPP_ACCESS_TOKEN:token,
    WHATSAPP_GRAPH_API_VERSION:version,WHATSAPP_PHONE_NUMBER_ID:destination}=process.env;
  const recordUnavailable=()=>prisma.whatsapp_events.createMany({
    data:[{event_hash:digest("phone-request-unavailable",row.id)}],skipDuplicates:true,
  });
  if(enabled!=="true" || !token || !/^v\d+\.0$/.test(version??"")){
    await recordUnavailable();
    return;
  }
  const body=ar?"لو بدأت التأكيد بنفسك، شارك رقم واتساب هنا، ثم ارجع ليلا خروجة وأرسل رسالة التأكيد مرة تانية.":
    "Only if you started verification, share your WhatsApp number here. Then return to Yalla 5roga and send the verification message again.";
  try {
    const result=await fetch(`https://graph.facebook.com/${version}/${destination}/messages`,{
      method:"POST",redirect:"error",signal:AbortSignal.timeout(5000),
      headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},
      body:JSON.stringify({messaging_product:"whatsapp",recipient_type:"individual",recipient:user,
        type:"interactive",interactive:{type:"request_contact_info",body:{text:body},
          action:{name:"request_contact_info"}}})
    });
    const response=await result.json().catch(()=>null) as {
      messages?:{id?:unknown}[];
      error?:{code?:number};
    }|null;
    const messageId=response?.messages?.[0]?.id;
    if(result.ok && typeof messageId==="string" && messageId.length>0){
      await prisma.whatsapp_events.createMany({
        data:[{event_hash:digest("phone-request-accepted",row.id)}],skipDuplicates:true,
      });
      metric("contact_requested");
      return;
    }
    metric(response?.error?.code===10?"contact_permission_denied":"contact_request_failed");
  }catch{
    metric("contact_request_failed");
  }
  await recordUnavailable();
}
