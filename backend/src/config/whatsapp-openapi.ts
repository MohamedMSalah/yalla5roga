const text={type:"string"};
const json=(schema:unknown)=>({required:true,content:{"application/json":{schema}}});
const post=(operationId:string,summary:string,properties:Record<string,unknown>,required=Object.keys(properties))=>({
  post:{tags:["Authentication"],operationId,summary,security:[],requestBody:json({type:"object",required,properties}),
    responses:{[operationId==="startWhatsApp"?"201":"200"]:{description:operationId==="startWhatsApp"?
      "data contains id, credential (confidential), expiresAt and link. Send only the link to WhatsApp.":
      "data.state is backward-compatible: PENDING, VERIFIED, EXPIRED, CANCELLED, FAILED or CONSUMED. data.phase exposes the authoritative state machine value (WAITING_FOR_WHATSAPP_MESSAGE, WAITING_FOR_CONTACT_SHARE, CONTACT_RECEIVED, PHONE_MISMATCH, VERIFIED, CONSUMED, EXPIRED, CANCELLED, FAILED). When data.phoneRequired is true, data.phoneShareRequest is PENDING, ACCEPTED or UNAVAILABLE and data.contactRequestStatus holds the granular contact-request state. Additional fields: failureReason, attempts, maxAttempts, expiresAt. Submit id.credential as phoneVerificationToken to signup, recovery/verify, users/sync or account deletion."},
      "400":{description:"Invalid request or INVALID_PHONE"},"401":{description:"APP_CHECK_REQUIRED, VERIFICATION_INVALID or invalid session"},
      "429":{description:"Too many requests. Respect Retry-After."},
      "500":{description:"Internal error. Use X-Request-ID for support."},
      "503":{description:"WHATSAPP_UNAVAILABLE or temporary server outage"}}}
});
const proof={id:{...text,format:"uuid"},credential:{...text,format:"password",minLength:43,maxLength:43}};
export const whatsAppPaths={
 "/monitoring/whatsapp":{get:{tags:["WhatsApp"],security:[{monitoringToken:[]}],operationId:"whatsAppDiagnostics",summary:"Private operator bearer token. UTC reservations and estimated micros, or one invitation delivery state. Configuration does not imply connectivity.",
 parameters:[{name:"invitationId",in:"query",schema:{type:"string",format:"uuid"}}],
 responses:{"200":{description:"Redacted diagnostics including contactRequestsConfigured and verificationRepliesConfigured, or delivery state"},"401":{description:"Operator token required"},"404":{description:"Unavailable"}}}},
 "/api/auth/whatsapp":post("startWhatsApp","Create a challenge. Change and delete require Bearer authentication. Verify the registered number first, then send its single-use change proof for the replacement number. Older password clients can use currentPassword.",
 {phone:text,purpose:{...text,enum:["signup","recovery","change","delete"]},session:{...text,minLength:32,maxLength:64},language:{...text,enum:["en","ar"]},currentPhoneProof:{...text,format:"password"},currentPassword:{...text,format:"password",deprecated:true}},["phone","purpose","session"]),
 "/api/auth/whatsapp/status":post("checkWhatsApp","Check verification without consuming it. A securely matched native self-share completes automatically. CONTACT_RECEIVED is retained for legacy sessions.",proof),
 "/api/auth/whatsapp/cancel":post("cancelWhatsApp","Invalidate a pending or verified challenge",proof),
 "/webhooks/whatsapp":{
 get:{tags:["WhatsApp"],operationId:"subscribeWhatsApp",security:[],parameters:["hub.mode","hub.verify_token","hub.challenge"].map(name=>({name,in:"query",required:true,schema:text})),responses:{"200":{description:"Plaintext challenge"},"403":{description:"Incorrect token"}}},
 post:{tags:["WhatsApp"],operationId:"receiveWhatsApp",security:[],parameters:[{name:"X-Hub-Signature-256",in:"header",required:true,schema:text}],requestBody:json({type:"object",required:["object","entry"],properties:{object:text,entry:{type:"array",items:{type:"object"}}}}),responses:{"200":{description:"Acknowledged"},"403":{description:"Incorrect signature or destination"},"400":{description:"Invalid event"},"503":{description:"Webhook unavailable or retryable contact delivery received before the request was recorded"}}}
 }
};
