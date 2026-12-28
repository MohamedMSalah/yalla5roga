import { z } from "zod";
import { feedbackBody } from "../validators/users/settings.validator.js";

export function extendSettings(spec: {paths: Record<string,unknown>}) {
  for (const [path, operationId, schema, status, result] of [
    ["/api/users/me/feedback","submitFeedback",feedbackBody,201,
      {type:"object",required:["reference"],properties:{reference:{type:"string",format:"uuid"}}}],
  ] as const) {
    const {$schema: _, ...body} = z.toJSONSchema(schema,{target:"openapi-3.0", io:"input"});
    spec.paths[path] = {post:{operationId,tags:["Settings"],security:[{bearerAuth:[]}],
      summary: "Submit feedback with optional JPEG and diagnostic details",
      requestBody:{required:true,content:{"application/json":{schema:body}}},
      responses:{[status]:{description:"Private, no-store",content:{"application/json":{schema:{
        type:"object",required:["success","data"],properties:{success:{type:"boolean"},data:result}}}}},
        400:{description:"Invalid input"},401:{description:"Authentication required"},403:{description:"Identity verification failed"},413:{description:"Request too large"},429:{description:"Rate limit exceeded"}}}};
  }
}
