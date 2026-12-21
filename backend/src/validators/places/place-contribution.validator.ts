import { z } from "zod";

const text = (min: number, max: number) => z.string().trim().min(min).max(max)
  .regex(/^[^\p{Cc}\u202a-\u202e\u2066-\u2069]+$/u, "Use plain text")
  .regex(/[\p{L}\p{N}]/u, "Provide meaningful text");
const common = { ownerClaim: z.boolean().default(false), details: text(10, 1000) };
const uuid = z.uuid().toLowerCase();
export const contributionBody = z.discriminatedUnion("kind", [
  z.strictObject({ ...common, kind: z.literal("new_place"), name: text(2, 200),
    address: text(2, 1000).optional(), categoryId: text(1, 64),
    latitude: z.number().min(21).max(32), longitude: z.number().min(24).max(37) }),
  z.strictObject({ ...common, kind: z.enum(["correction", "closed", "prohibited"]), placeId: z.guid().toLowerCase() }),
  z.strictObject({ ...common, kind: z.literal("duplicate"), placeId: z.guid().toLowerCase(), duplicateOf: z.guid().toLowerCase() }),
]).refine(item => item.kind !== "duplicate" || item.placeId !== item.duplicateOf,
  "Duplicate reports require two distinct branches");
export const decisionBody = z.strictObject({ status: z.enum(["approved", "rejected"]), reason: text(10, 500) });
export const contributionId = z.strictObject({ id: uuid });
export const contributionPage = z.strictObject({ limit: z.coerce.number().int().min(1).max(50).default(20),
  cursor: uuid.optional() });
export type Contribution = z.infer<typeof contributionBody>;
export type Decision = z.infer<typeof decisionBody>;
export type ContributionPage = z.infer<typeof contributionPage>;
