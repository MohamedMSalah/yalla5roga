import { prisma } from "../config/database.js";
import { notifyOutingParticipants } from "../services/notifications/outing-notifier.js";
import { listEligibleVoterIds } from "../services/outings/outing-participants.js";
import { lockOuting } from "../services/outings/outing-v2.js";
import { DepartureReminderEligibilityPolicy, fingerprint } from "../services/notifications/departure-reminder-eligibility.policy.js";
import { persistNotifications } from "../services/notifications/persist-notification.js";
import { emitDataChange } from "../realtime/data-changes.js";
import { AppError } from "../utils/errors.js";
import { persistInvitationDecision } from "../services/notifications/group-notifier.js";
import {
  arrivalWindowOpen,
  arrivalWindowEnd,
} from "../services/outings/arrival-policy.js";

let nextInvitationSweep = 0;

/** Rolling time windows plus durable event keys make multiple workers/restarts safe. */
export async function enqueueDueNotificationReminders(now = new Date()) {
  const hour = new Date(now.getTime() + 3_600_000);
  let cursor: string | undefined;
  for (;;) {
    const rows = await prisma.outings.findMany({
      where: {
        status: { in: ["voting", "confirmed"] },
        OR: [
          { outing_voting_rounds_ref: { is: { status: "active", ends_at: { gt: now, lte: hour } } } },
          { scheduled_at: { gt: now, lte: hour } },
          {
            status: "confirmed",
            scheduled_at: {
              lte: now,
              gte: new Date(now.getTime() - 86_400_000),
            },
          },
        ],
      },
      orderBy: { id: "asc" },
      select: { id: true },
      take: 100,
      ...(cursor ? { cursor: { id: cursor }, skip: 1 } : {}),
    });
    for (const candidate of rows)
      await prisma.$transaction(async (tx) => {
        const outing = await lockOuting(tx, candidate.id);
        if (!outing || ["cancelled", "past"].includes(outing.status)) return;
        if (
          outing.status === "voting" &&
          !outing.vote_closed_at &&
          outing.vote_ends_at &&
          outing.vote_ends_at > now &&
          outing.vote_ends_at <= hour
        ) {
          await notifyOutingParticipants(
            {
              outing,
              type: "vote",
              eventType: "voting_deadline_approaching",
              body: `Voting for ${outing.title} closes within 1 hour.`,
              eventKey: `voting_deadline_approaching:${outing.id}:${outing.vote_ends_at.toISOString()}`,
              data: { deadline: outing.vote_ends_at.toISOString() },
            },
            tx,
          );
        }
        const start = outing.scheduled_at;
        if (!start) return;
        const schedule = start.toISOString();
        if (start > now && start <= hour) {
          await notifyOutingParticipants(
            {
              outing,
              type: "outing",
              eventType: "outing_reminder",
              body: `${outing.title} starts within 1 hour.`,
              eventKey: `outing_reminder:${outing.id}:${schedule}`,
              data: { schedule },
            },
            tx,
          );
          if (outing.status === "confirmed" && outing.location_name)
            await notifyOutingParticipants(
              {
                outing,
                type: "outing",
                eventType: "venue_reminder",
                body: `Meet at ${outing.location_name} for ${outing.title}.`,
                eventKey: `venue_reminder:${outing.id}:${schedule}`,
                data: { schedule },
              },
              tx,
            );
        }
        if (arrivalWindowOpen(outing, now)) {
          const venue =
            (outing.location_latitude != null &&
              outing.location_longitude != null) ||
            (outing.location_place_id &&
              (await tx.places.findFirst({
                where: {
                  id: outing.location_place_id,
                },
              })));
          if (!venue) return;
          const ids = await listEligibleVoterIds(outing, tx);
          const arrived = new Set(
            (
              await tx.outing_arrivals.findMany({
                where: { outing_id: outing.id },
              })
            ).map((a) => a.user_id),
          );
          await notifyOutingParticipants(
            {
              outing,
              type: "outing",
              eventType: "arrival_reminder",
              body: `${outing.title} is starting. Open the outing to check in when you arrive.`,
              userIds: ids.filter((id) => !arrived.has(id)),
              eventKey: `arrival_reminder:${outing.id}:${schedule}`,
              data: {
                schedule,
                expiresAt: arrivalWindowEnd(outing)!.toISOString(),
              },
            },
            tx,
          );
        }
      });
    if (rows.length < 100) break;
    cursor = rows[rows.length - 1]!.id;
  }
  await enqueueDueDepartureReminders(now);
  if (now.getTime() >= nextInvitationSweep) {
    // Reuse this worker; avoid scanning invitations every five-second dispatch tick.
    await prisma.$transaction(async tx => {
      const due = await tx.group_invitations.findMany({
        where: { status: "pending", expires_at: { lte: now } }, select: { id: true }, take: 100,
        orderBy: { expires_at: "asc" },
      });
      if (!due.length) return;
      const expired = await tx.group_invitations.updateManyAndReturn({
        where: { id: { in: due.map(row => row.id) }, status: "pending", expires_at: { lte: now } },
        data: { status: "expired", resolved_at: now },
      });
      for (const invitation of expired) await persistInvitationDecision(tx, invitation);
    });
    nextInvitationSweep = now.getTime() + 60_000;
  }
}

export async function enqueueDueDepartureReminders(now = new Date(), policy = new DepartureReminderEligibilityPolicy()) {
  const candidates = await prisma.departure_reminders.findMany({
    where: { status: "pending", scheduled_send_at: { lte: now } },
    orderBy: [{ scheduled_send_at: "asc" }, { id: "asc" }], take: 100,
    select: { id: true, user_id: true, outing_id: true },
  });
  for (const candidate of candidates) {
    const queued = await prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM users WHERE id=${candidate.user_id} FOR SHARE`;
      await tx.$queryRaw`SELECT id FROM outings WHERE id=${candidate.outing_id}::uuid FOR SHARE`;
      const [lock] = await tx.$queryRaw<Array<{ id: string }>>`
        SELECT id FROM departure_reminders WHERE id=${candidate.id}::uuid AND status='pending' FOR UPDATE SKIP LOCKED
      `;
      if (!lock) return false;
      const reminder = await tx.departure_reminders.findUniqueOrThrow({ where: { id: lock.id } });
      const evaluation = await policy.resolve(tx, reminder.user_id, reminder.outing_id, now).catch((error: unknown) => {
        if (error instanceof AppError && [403, 404].includes(error.statusCode)) return null;
        throw error;
      });
      const valid = evaluation?.start && evaluation.inputs && evaluation.travelInputVersion === reminder.travel_input_version &&
        reminder.input_fingerprint === fingerprint([evaluation.inputs, evaluation.view.preparation_buffer_minutes, evaluation.travelInputVersion]);
      if (!valid || !evaluation?.start) {
        await tx.departure_reminders.update({ where: { id: reminder.id }, data: { status: "stale" } });
        return false;
      }
      const [event] = await persistNotifications(tx, {
        recipients: [reminder.user_id], eventKey: `departure_reminder:${reminder.deduplication_key}`,
        eventType: "departure_reminder", type: "departure_reminder", outingId: reminder.outing_id,
        title: "Time to get ready", body: "Check your outing for your estimated departure time.",
        expiresAt: evaluation.start, data: { schedule: evaluation.start.toISOString() },
      });
      if (!event) return false;
      await tx.departure_reminders.update({
        where: { id: reminder.id }, data: { status: "processing", notification_event_id: event.eventId },
      });
      return true;
    });
    if (queued) emitDataChange({ kind: "inbox" }, [candidate.user_id]);
  }
}
