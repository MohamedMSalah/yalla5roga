import { prisma } from "../../config/database.js";
import { getFirebaseAuth } from "../../config/firebase.js";
import { tryNormalizePhoneNumber } from "./normalize-phone.js";
import { UnauthorizedError } from "../../utils/errors.js";
import type {Auth} from "firebase-admin/auth";
import {consume} from "../whatsapp/verification.js";
import {deletionInProgress,phoneAlreadyRegistered} from "../users/account-deletion-access.js";

export type PhoneProof={uid:string;phone:string};
type Options={signup:true;phone:string}|{purpose:"change"|"delete";actor:string};
export class FirebasePhoneIdentity {
  constructor(private readonly auth:()=>Pick<Auth,"getUser"|"getUserByPhoneNumber"|"createUser"|"updateUser">=getFirebaseAuth){}
  async verifyProof(token:string,options:Options):Promise<PhoneProof>{
    if(!("signup" in options)){
      const {phone}=await consume(token,options.purpose,options.actor);
      return {phone,uid:options.actor};
    }
    const {phone}=await consume(token,"signup",null,options.phone);
    const owner=await prisma.users.findUnique({where:{phone},select:{id:true,status:true}});
    if(owner?.status==="deletion_pending")throw deletionInProgress();
    if(owner)throw phoneAlreadyRegistered();
    const auth=this.auth();
    const existing=await auth.getUserByPhoneNumber(phone).catch((e:unknown)=>{
      if((e as {code?:string}).code==="auth/user-not-found")return null;
      throw e;
    });
    if(existing)throw phoneAlreadyRegistered();
    const {uid}=await auth.createUser({phoneNumber:phone});
    return {uid,phone};
  }
  async verifyRecoveryProof(token:string){
    const proof=await consume(token,"recovery",null);
    const user=await this.auth().getUserByPhoneNumber(proof.phone);
    if(user.disabled)throw new UnauthorizedError();
    return {...proof,uid:user.uid};
  }
  async verifiedPhone(uid:string){
    const user=await this.auth().getUser(uid);
    return user.disabled?null:tryNormalizePhoneNumber(user.phoneNumber??"");
  }
  async bindPhone(uid:string,proof:PhoneProof){
    if(uid!==proof.uid)throw new UnauthorizedError();
    await this.auth().updateUser(uid,{phoneNumber:proof.phone});
  }
}
