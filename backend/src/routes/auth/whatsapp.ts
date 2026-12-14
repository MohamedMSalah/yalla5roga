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
    let verificationConfigured=false;
    try{reverse();verificationConfigured=true}catch{/* disabled */}
    res.json({success:true,data:{webhookConfigured:ready(),verificationConfigured}});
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
