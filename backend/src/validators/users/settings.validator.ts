import { z } from "zod";

const label = z.string().trim().min(1).max(64).regex(/^[\p{L}\d ._()+/-]+$/u);
export const feedbackBody = z.strictObject({
  requestId: z.uuid(),
  category: z.enum(["bug","feature","general","account","privacy"]),
  description: z.string().trim().min(10).max(2000)
    .refine(text => !/[\x00-\x08\x0b\x0c\x0e-\x1f]|bearer\s+\S+|(?:password|api[_-]?key|access[_-]?token)\s*[:=]|eyJ[\w-]+\.[\w-]+\.[\w-]+/i.test(text)),
  diagnostics: z.strictObject({ version: label, build: label, os: label, model: label }).optional(),
  screenshot: z.string().max(80000).pipe(z.base64()).optional(),
});
export type Feedback = z.infer<typeof feedbackBody>;
