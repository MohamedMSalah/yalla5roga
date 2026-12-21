import { prisma } from "../../config/database.js";
import type { Prisma } from "@prisma/client";
import type { OutingScope } from "../../types/outings/outing.types.js";
import { ValidationError } from "../../utils/errors.js";
import { listEligibleVoterIds } from "../outings/outing-participants.js";

// Inline tokens survive REST, Socket.IO, pagination and the existing offline queue.
// Both components are URI encoded; display names are canonicalized from Neon.
const tokenPattern = /<@([^|<>]+)\|([^<>]*)>/g;

/** Chat and voting both require current accepted participation. */
export function chatParticipantIds(outing: Pick<OutingScope, "id">,
  db: Prisma.TransactionClient = prisma,
): Promise<string[]> {
  return listEligibleVoterIds(outing, db);
}

export type MentionValidationDeps = {
  listParticipantIds?: (outing: Pick<OutingScope, "id">) => Promise<string[]>;
  findActiveUsers?: (ids: string[]) => Promise<Array<{ id: string; name: string }>>;
};

export function mentionedUserIds(text: string): string[] {
  try {
    return [...new Set([...text.matchAll(tokenPattern)].map((m) => decodeURIComponent(m[1]!)),
      ),
    ];
  } catch {
    throw new ValidationError("Invalid mention encoding");
  }
}

export async function canonicalizeMentions(
  text: string,
  outing: Pick<OutingScope, "id">,
  deps: MentionValidationDeps = {},
): Promise<string> {
  const ids = mentionedUserIds(text);
  if (!ids.length) return text;
  if (ids.some((id) => !id.trim())) {
    throw new ValidationError("Invalid mention target");
  }
  if (ids.length > 50) throw new ValidationError("Too many mentions");
  const listParticipantIds = deps.listParticipantIds ?? chatParticipantIds;
  const findActiveUsers =
    deps.findActiveUsers ??
    ((userIds: string[]) =>
      prisma.users.findMany({
        where: { id: { in: userIds }, status: "active" },
        select: { id: true, name: true },
      }));
  const participants = new Set(await listParticipantIds(outing));
  if (ids.some((id) => !participants.has(id))) {
    throw new ValidationError("Mentions must reference current outing members");
  }
  const users = await findActiveUsers(ids);
  const names = new Map(users.map((u) => [u.id, u.name]));
  if (names.size !== ids.length) throw new ValidationError("Mentioned user not found");
  const result = text.replace(tokenPattern, (_, id: string) =>
    `<@${encodeURIComponent(decodeURIComponent(id))}|${encodeURIComponent(names.get(decodeURIComponent(id))!)}>`,
  );
  if (result.length > 2000) throw new ValidationError("Message with mentions exceeds 2000 characters");
  return result;
}
