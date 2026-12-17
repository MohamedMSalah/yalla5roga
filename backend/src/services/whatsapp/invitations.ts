import type { Prisma } from "@prisma/client";
import {prisma} from "../../config/database.js";
import {digest,metric,ready} from "./verification.js";
import {primaryInviteDeepLink} from "../notifications/deep-link.js";
import {readOuting} from "../outings/outing-v2.js";
import {notifyOutingParticipants} from "../notifications/outing-notifier.js";

type Tx=Prisma.TransactionClient;
const env=process.env;
const template=(kind:string)=>env["WHATSAPP_"+kind.toUpperCase()+"_INVITATION_TEMPLATE"];
export function enabled(kind:string){
  return ready() && env.WHATSAPP_INVITATIONS_ENABLED==="true" && /^v\d+\.0$/.test(env.WHATSAPP_GRAPH_API_VERSION??"") &&
    Boolean(env.WHATSAPP_ACCESS_TOKEN) && /^[a-z0-9_]+$/.test(template(kind)??"") &&
    ["DAILY_MESSAGE_BUDGET","MONTHLY_MESSAGE_BUDGET","INVITATION_UNIT_MICROS"].every(k=>{
      const n=Number(env["WHATSAPP_"+k]);return Number.isSafeInteger(n)&&n>0&&n<2147483647;
    });
}
async function permission(tx:Tx,phone:string){
  const row=await tx.whatsapp_consent.findUnique({where:{phone_hash:digest("consent",phone)}});
  return row?.evidence && row.valid_until>new Date() && ["en","ar"].includes(row.language)?row.language:null;
}
export async function enqueueInvitation(tx:Tx,id:string,kind:string,phone:string){
  if(!enabled(kind)||!phone.startsWith("+20")||!await permission(tx,phone))return;
  await tx.whatsapp_dispatch.createMany({data:[{invitation_id:id,kind}],skipDuplicates:true});
}
export async function claimOutings(tx:Tx,phone:string,userId:string,now:Date){
  const rows=await tx.outing_phone_invitations.findMany({where:{phone,expires_at:{gt:now}}});
  for(const row of rows){
    const outing=await readOuting(row.outing_id,tx);
    if(!outing||["cancelled","past"].includes(outing.status)||outing.created_by===userId)continue;
    if(!(await tx.outing_phone_invitations.deleteMany({where:{id:row.id,phone,expires_at:{gt:new Date()}}})).count)continue;
    const result=await tx.outing_participants.createMany({data:[{outing_id:outing.id,user_id:userId,
      participation_source:"explicit_invitation",invited_by_user_id:outing.created_by,status:"pending",
      invited_at:now,expires_at:row.expires_at}],skipDuplicates:true});
    if(result.count)await notifyOutingParticipants({outing,type:"invitation",eventType:"outing_invite",
      body:"You were invited to "+outing.title,eventKey:"outing_invite:"+row.id,userIds:[userId],actionRequired:true},tx);
  }
}
async function details(tx:Tx,id:string,kind:string){
  const expires_at={gt:new Date()};
  if(kind==="group"){
    const row=await tx.group_invitations.findFirst({where:{id,status:"pending",invitee_user_id:null,expires_at},
      include:{groups_ref:{select:{name:true}},users_via_invited_by_user_id:{select:{name:true,status:true}}}});
    if(!row||row.users_via_invited_by_user_id.status!=="active"||!await tx.group_members.findUnique({where:{
      group_id_user_id:{group_id:row.group_id,user_id:row.invited_by_user_id}}}))return;
    return {phone:row.invited_phone,name:row.users_via_invited_by_user_id.name,title:row.groups_ref.name,
      link:primaryInviteDeepLink({invitationId:id,groupId:row.group_id})};
  }
  const row=await tx.outing_phone_invitations.findFirst({where:{id,expires_at},include:{outing:true}});
  if(!row||row.outing.status!=="confirmed")return;
  const user=await tx.users.findUnique({where:{id:row.outing.created_by,status:"active"},select:{name:true}});
  if(!user)return;
  return {phone:row.phone,name:user.name,title:row.outing.title,link:(env.APP_DOWNLOAD_URL??"")+"/invite/"+id};
}
const graph=()=> "https://graph.facebook.com/"+env.WHATSAPP_GRAPH_API_VERSION+"/";
function options(){return {headers:{Authorization:"Bearer "+env.WHATSAPP_ACCESS_TOKEN,"Content-Type":"application/json"},
  redirect:"error" as const,signal:AbortSignal.timeout(8000)}}
async function approved(name:string,language:string){
 const query=new URLSearchParams({name,fields:"name,status,language,category,components"});
 const r=await fetch(graph()+env.WHATSAPP_BUSINESS_ACCOUNT_ID+"/message_templates?"+query,options());
 if(!r.ok)throw Error("Template lookup unavailable");
 const json=await r.json() as {data?:Array<{name:string;language:string;status:string;category:string;components:{type:string;text:string}[]}>};
 return json.data?.some(t=>t.name===name&&t.language===language&&t.status==="APPROVED"&&t.category==="MARKETING"&&
   t.components.length===1&&t.components[0].type==="BODY"&&t.components[0].text.match(/\{\{\d+\}\}/g)?.join()==="{{1}},{{2}},{{3}}");
}
export async function dispatchOne(){
 if(!["group","outing","special_event"].some(enabled))return;
 // Match the database clock and microsecond precision of the next_at default.
 // The transactional reservation below still arbitrates concurrent workers.
 const [row]=await prisma.$queryRaw<Array<{invitation_id:string;kind:string;attempts:number}>>`
   SELECT invitation_id,kind,attempts FROM whatsapp_dispatch
   WHERE state='queued' AND next_at<=CURRENT_TIMESTAMP
   ORDER BY next_at ASC LIMIT 1`;
 if(!row)return;
 const {invitation_id:id,kind}=row;
 const where={invitation_id:id,state:"queued",attempts:row.attempts};
 const stop=async(state:string)=>prisma.whatsapp_dispatch.updateMany({where,data:{state}});
 const name=template(kind);
 if(!enabled(kind)||!name)return stop("disabled");
 const invite=await details(prisma,id,kind);
 if(!invite||!invite.link.startsWith("https://"))return stop("expired");
 const language=await permission(prisma,invite.phone);
 if(!language)return stop("opted_out");
 const retry=async(state:string)=>{
   const next_at=new Date(Date.now()+(2**row.attempts*30+Math.random()*15)*1000);
   await prisma.whatsapp_dispatch.updateMany({where:{...where,state},data:{next_at,state:row.attempts>=3?"failed":"queued",
     reserved_at:null,estimated_micros:0,attempts:{increment:1}}});
 };
 try{if(!await approved(name,language))return stop("unapproved")}catch{metric("provider_unavailable");return retry("queued")}
 const reserved=await prisma.$transaction(async tx=>{
   await tx.$executeRaw`SELECT pg_advisory_xact_lock(785021421)`;
   const current=await details(tx,id,kind);
   if(!current||current.phone!==invite.phone||await permission(tx,invite.phone)!==language||
     await tx.users.findUnique({where:{phone:invite.phone},select:{id:true}})){
     await tx.whatsapp_dispatch.updateMany({where,data:{state:"ineligible"}});return false;
   }
   const now=new Date(),day=new Date(now),month=new Date(now);
   day.setUTCHours(0,0,0,0);month.setUTCDate(1);month.setUTCHours(0,0,0,0);
   for(const [period,date] of [["DAILY",day],["MONTHLY",month]] as const){
     const used=await tx.whatsapp_dispatch.count({where:{reserved_at:{gte:date}}});
     if(used+1>=0.8*Number(env["WHATSAPP_"+period+"_MESSAGE_BUDGET"])) metric("budget_warning_"+period.toLowerCase());
     if(used>=Number(env["WHATSAPP_"+period+"_MESSAGE_BUDGET"])){
       metric("budget_limit");await tx.whatsapp_dispatch.updateMany({where,data:{state:"budget_limit"}});return false;
     }
   }
   return (await tx.whatsapp_dispatch.updateMany({where,data:{state:"sending",reserved_at:now,
     estimated_micros:Number(env.WHATSAPP_INVITATION_UNIT_MICROS)}})).count===1;
 });
 if(!reserved)return;
 // Once the request leaves this process an ambiguous response must never trigger another paid send.
 let state="unknown",provider_id:string|undefined;
 try{
   const r=await fetch(graph()+env.WHATSAPP_PHONE_NUMBER_ID+"/messages",{...options(),method:"POST",body:JSON.stringify({
     messaging_product:"whatsapp",to:invite.phone.slice(1),type:"template",biz_opaque_callback_data:id,
     template:{name,language:{code:language},components:[{type:"body",parameters:[invite.name,invite.title,invite.link].map(text=>({type:"text",text:text.replace(/\s+/g," ").trim()}))}]}
   })});
   if(r.status===429)return retry("sending");
   if(r.ok){
     const json=await r.json() as {messages?:{id?:string}[]};
     provider_id=json.messages?.[0]?.id;
     if(provider_id)state="sent";
   }else if(r.status>=400&&r.status<500)state="failed";
 }catch{metric("provider_unavailable")}
 await prisma.whatsapp_dispatch.updateMany({where:{invitation_id:id,state:"sending"},data:{state,provider_id}});
 metric("invitation_"+state);
}
