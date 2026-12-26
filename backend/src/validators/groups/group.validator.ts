import { z } from "zod";
import { optionalMediaImageUrlSchema } from "../media/image-url.validator.js";

/** Empty string is allowed and stored as the DB default cover. */
const optionalImageUrl = optionalMediaImageUrlSchema;

export const createGroupBodySchema = z.object({
  name: z.string().trim().min(3).max(30),
  bio: z.string().trim().max(160).optional(),
  image_url: optionalImageUrl,
  create_request_key: z.string().trim().min(1).max(128).optional(),
  invitee_phones: z.array(z.string().trim().min(7).max(24)).max(50).optional(),
});

export const lookupGroupInviteesBodySchema = z.strictObject({
  phones: z.array(z.string().trim().min(7).max(24)).min(1).max(50),
});

export const updateGroupBodySchema = z.object({
  name: z.string().trim().min(3).max(30).optional(),
  bio: z.string().trim().max(160).optional(),
  image_url: optionalImageUrl,
});

export const groupIdParamsSchema = z.object({
  id: z.uuid(),
});

export const listGroupsQuerySchema = z.object({
  userId: z.string().min(1).optional(),
});

export const currentGroupsQuerySchema = z.object({
  ids: z.string().refine((value) => z.array(z.uuid()).min(1).max(50).safeParse(value.split(",")).success, {
    message: "Expected 1 to 50 comma-separated group UUIDs",
  }).optional(),
});

export const addGroupMemberBodySchema = z.object({
  phoneNumber: z
    .string()
    .trim()
    .min(8)
    .max(20)
    .regex(/^\+?[0-9\s().-]+$/, "phoneNumber must be a valid phone number"),
  role: z.enum(["member"]).optional(),
});

export const groupMemberParamsSchema = z.object({
  id: z.uuid(),
  userId: z.string().min(1),
});

export const inviteToGroupBodySchema = z.object({
  whatsappOptIn: z.boolean().optional(),
  phoneNumber: z.string().trim().min(8).max(20),
});

export const pendingMembershipParamsSchema = z.object({
  id: z.uuid(),
  invitationId: z.uuid(),
});

export const invitationIdParamsSchema = z.object({
  invitationId: z.uuid(),
});
