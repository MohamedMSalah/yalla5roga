import { prisma } from "../../config/database.js";
import { ForbiddenError } from "../../utils/errors.js";
import type { Feedback } from "../../validators/users/settings.validator.js";

export class SettingsRepository {
  async submit(uid: string, data: Feedback, screenshot: Buffer | null) {
    return prisma.$transaction(async tx => {
      const active = await tx.$queryRaw<object[]>`SELECT id FROM users
        WHERE id=${uid} AND status='active' FOR SHARE`;
      if (!active.length) throw new ForbiddenError("Account unavailable");
      const rows = await tx.$queryRaw<{reference: string}[]>`
        INSERT INTO support_feedback(user_id, request_id, category, description, diagnostics, screenshot)
        VALUES(${uid},${data.requestId}::uuid,${data.category},${data.description},
          ${data.diagnostics ? JSON.stringify(data.diagnostics) : null}::jsonb,${screenshot})
        ON CONFLICT(user_id,request_id) DO NOTHING RETURNING reference`;
      if (rows[0]) return rows[0];
      const [prior] = await tx.$queryRaw<{reference:string}[]>`SELECT reference FROM support_feedback
        WHERE user_id=${uid} AND request_id=${data.requestId}::uuid`;
      if (!prior) throw new ForbiddenError("Submission unavailable");
      return prior;
    });
  }
}
