import type { Prisma } from "@prisma/client";
import type { NotificationEventType } from "../../types/notifications/notification-event.types.js";
import type { NotificationType } from "../../types/notifications/notification.types.js";
import { prisma } from "../../config/database.js";
import type { Outing } from "../../types/outings/outing.types.js";
import { listEligibleVoterIds } from "../outings/outing-participants.js";
import { emitDataChange } from "../../realtime/data-changes.js";
import { persistNotifications, type NotificationDisplayType } from "./persist-notification.js";

type NotifyInput = {
  outing: Outing;
  type: NotificationType;
  eventType: NotificationEventType;
  displayType?: NotificationDisplayType;
  body: string;
  eventKey: string;
  actionRequired?: boolean;
  userIds?: string[];
  excludeUserId?: string;
  data?: Record<string, string>;
};

export async function notifyOutingParticipants(
  input: NotifyInput,
  tx?: Prisma.TransactionClient,
): Promise<void> {
  const write = async (db: Prisma.TransactionClient) => {
    const recipients = [
      ...new Set(
    input.userIds ?? (await listEligibleVoterIds(input.outing, db)),
  ),
    ].filter((id) => id !== input.excludeUserId);
    await persistNotifications(db, {
      recipients,
      eventKey: input.eventKey,
      eventType: input.eventType,
      displayType: input.displayType,
    type: input.type,
          title: input.outing.title,
      body: input.body,
      actionRequired: input.actionRequired,
      outingId: input.outing.id,
      groupId: input.outing.group_id,
      data: input.data,
      });
    return recipients;
  };
  const recipients = tx ? await write(tx) : await prisma.$transaction(write);
  if (!tx) emitDataChange({ kind: "inbox" }, recipients);
}
