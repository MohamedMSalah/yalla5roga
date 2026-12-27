import { outboundConfiguration } from "../../services/whatsapp/messages.js";
import {enabled} from "../../services/whatsapp/invitations.js";
import {reverse} from "../../services/whatsapp/verification.js";
import {prisma} from "../../config/database.js";
import {normalizePhoneNumber} from "../../services/phone/normalize-phone.js";
import {verifyPassword} from "../../services/auth/password.js";
import express,{type Application} from "express";
import {z} from "zod";
import {check,createChallenge,equal,metric,ready} from "../../services/whatsapp/verification.js";
import {receive,signed} from "../../services/whatsapp/webhook.js";
import {verifyAppSession} from "../../middleware/auth.middleware.js";
import {UnauthorizedError,ValidationError} from "../../utils/errors.js";

const create=z.object({phone:z.string().max(40),purpose:z.enum(["signup","recovery","change","delete"]),
  currentPassword:z.string().max(128).optional(),session:z.string().regex(/^[\w-]{32,64}$/),language:z.enum(["ar","en"]).default("en")}).strict();
const lookup=z.object({id:z.string().uuid(),credential:z.string().regex(/^[\w-]{43}$/)}).strict();
export function installWhatsApp(app:Application){
  app.get("/monitoring/whatsapp",async(req,res)=>{
    res.set("Cache-Control","no-store");
    const token=process.env.MONITORING_TOKEN;
    if(!token||token.length<24){res.sendStatus(404);return}
    if(!equal(req.get("Authorization")??"","Bearer "+token)){res.sendStatus(401);return}
    const id=req.query.invitationId;
    if(id!==undefined){
      const valid=z.string().uuid().safeParse(id);
      if(!valid.success){res.sendStatus(400);return}
      const data=await prisma.whatsapp_dispatch.findUnique({where:{invitation_id:valid.data},
        select:{kind:true,state:true,attempts:true,reserved_at:true,estimated_micros:true}});
      res.status(data?200:404).json({success:Boolean(data),data});return;
    }
    const day=new Date(),month=new Date(day);
    day.setUTCHours(0,0,0,0);month.setUTCDate(1);month.setUTCHours(0,0,0,0);
    const total=async(date:Date)=>{
      const usage=await prisma.whatsapp_dispatch.aggregate({where:{reserved_at:{gte:date}},_count:true,_sum:{estimated_micros:true}});
      return {reserved:usage._count,estimatedMicros:usage._sum.estimated_micros??0};
    };
    let verificationConfigured=false;
    try{reverse();verificationConfigured=true}catch{/* disabled */}
    res.json({success:true,data:{webhookConfigured:ready(),verificationConfigured, ...outboundConfiguration(),
      configuredInvitations:["group","outing","special_event"].filter(enabled),day:await total(day),month:await total(month)}});
  });
  const hook="/webhooks/whatsapp";
  app.get(hook,(req,res)=>{
    res.set("Cache-Control","no-store");
    const token=req.query["hub.verify_token"], challenge=req.query["hub.challenge"];
    if(!ready() || req.query["hub.mode"]!=="subscribe" || typeof token!=="string" ||
      typeof challenge!=="string" || !equal(token,process.env.WHATSAPP_WEBHOOK_VERIFY_TOKEN!)){
      res.sendStatus(403);return;
    }
    res.type("text/plain").send(challenge);
  });
  app.post(hook,express.raw({type:"application/json",inflate:false,limit:"128kb"}),async(req,res)=>{
    if(!ready()){res.sendStatus(503);return}
    if(!Buffer.isBuffer(req.body)||!signed(req.body,req.get("X-Hub-Signature-256")??"",process.env.WHATSAPP_APP_SECRET!)){
      metric("invalid_signature");res.sendStatus(403);return;
    }
    res.sendStatus(await receive(req.body));
  });
}
export const challengeRoutes=express.Router();
challengeRoutes.use("/api/auth/whatsapp",(_req,res,next)=>{
  res.set("Cache-Control","no-store");
  next();
});
challengeRoutes.post("/api/auth/whatsapp",async(req,res)=>{
  const parsed=create.safeParse(req.body);
  if(!parsed.success)throw new ValidationError("Invalid verification request");
  let actor=null;
  if(["change","delete"].includes(parsed.data.purpose)){
    const bearer=/^Bearer (\S+)$/i.exec(req.get("Authorization")??"");
    if(!bearer)throw new UnauthorizedError();
    const user=await verifyAppSession(bearer[1],true).catch(()=>{throw new UnauthorizedError()});
    actor=user.uid;
    if(parsed.data.purpose==="delete"){
      const account=await prisma.users.findUnique({where:{id:actor},select:{phone:true}});
      if(!account?.phone||account.phone!==normalizePhoneNumber(parsed.data.phone))throw new UnauthorizedError();
    }
    if (parsed.data.purpose==="change"){
      const account=await prisma.users.findUnique({where:{id:actor},select:{password_hash:true}});
      if(!account || (account.password_hash && !await verifyPassword(parsed.data.currentPassword??"",account.password_hash)))
        throw new UnauthorizedError("Confirm your current password");
    }
  }
  const data=await createChallenge(parsed.data,req.ip??"unknown",actor);
  res.status(201).json({success:true,data});
});
for(const action of ["status","cancel"]){
  challengeRoutes.post("/api/auth/whatsapp/"+action,async(req,res)=>{
    const parsed=lookup.safeParse(req.body);
    if(!parsed.success)throw new ValidationError("Invalid verification request");
    const data=await check(parsed.data.id+"."+parsed.data.credential,action==="cancel");
    res.json({success:true,data});
  });
}
