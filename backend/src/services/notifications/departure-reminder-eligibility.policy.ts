import { createHash } from "node:crypto";
import type { Prisma } from "@prisma/client";
import { DepartureReminderRepository } from "../../repositories/notifications/departure-reminder.repository.js";
import type { TrustedTravelEstimate, TrustedTravelEstimateInputs } from "../../types/routing/trusted-travel-estimate.js";
import { GetEffectiveStartingLocationUseCase } from "../../usecases/users/starting-location-override.usecases.js";
import { ForbiddenError, NotFoundError } from "../../utils/errors.js";

export const fingerprint = (values: unknown) => createHash("sha256").update(JSON.stringify(values)).digest("hex");

export class DepartureReminderEligibilityPolicy {
  constructor(
    private readonly repository = new DepartureReminderRepository(),
    private readonly startingLocation = new GetEffectiveStartingLocationUseCase(),
  ) {}

  async requireAccess(tx: Prisma.TransactionClient, uid: string, outingId: string, lockOuting = false) {
    if (lockOuting) {
      await tx.$queryRaw`SELECT id FROM outings WHERE id = ${outingId}::uuid FOR SHARE`;
      await tx.$queryRaw`SELECT outing_id FROM outing_attendance WHERE outing_id = ${outingId}::uuid
        AND user_id = ${uid} FOR SHARE`;
      await tx.$queryRaw`SELECT p.id FROM places p INNER JOIN outings o ON o.selected_place_id = p.id
        WHERE o.id = ${outingId}::uuid FOR SHARE OF p`;
    }
    const outing = await tx.outings.findUnique({ where: { id: outingId } });
    if (!outing) throw new NotFoundError("Outing");
    const [access] = await tx.$queryRaw<Array<{ allowed: boolean }>>`
      SELECT v2_can_participate(${outingId}::uuid,${uid}) AS allowed
    `;
    if (!access?.allowed) {
      throw new ForbiddenError("Current outing access required");
    }
    return outing;
  }

  async resolve(tx: Prisma.TransactionClient, uid: string, outingId: string, now: Date) {
    const outing = await this.requireAccess(tx, uid, outingId, true);
    const preferences = await this.repository.preferences(tx, uid);
    const notifications = await tx.user_notification_preferences.findUnique({ where: { user_id: uid } });
    const attendance = await tx.outing_attendance.findUnique({
      where: { outing_id_user_id: { outing_id: outingId, user_id: uid } }, select: { status: true },
    });
    const start = outing.scheduled_at;
    const canReadLocation = start && start > now && (!outing.ends_at || outing.ends_at > now) &&
      outing.status === "confirmed";
    const starting = canReadLocation ? await this.startingLocation.read(tx, uid, { kind: "outing", id: outingId }) : null;
    const effective = starting?.effective;
    const location = effective?.location;
    const mode = effective?.transportation.mode ?? null;
    const starting_location = location ? { name: location.name, name_ar: location.name_ar, temporary: location.temporary } : null;
    const view = { ...preferences, starting_location, transportation_mode: mode };
    const [place] = outing.selected_place_id ? await tx.$queryRaw<Array<{ latitude: number; longitude: number }>>`
      SELECT latitude,longitude FROM discoverable_places WHERE id=${outing.selected_place_id}::uuid
    ` : [];
    const lat = outing.location_latitude ?? place?.latitude;
    const lon = outing.location_longitude ?? place?.longitude;
    const validVenue = lat != null && lon != null && Math.abs(lat) <= 90 && Math.abs(lon) <= 180 &&
      (!outing.selected_place_id || Boolean(place));
    const reason = !canReadLocation || !validVenue ? "OUTING_UNAVAILABLE"
      : attendance?.status !== "going" ? "RSVP_REQUIRED"
      : !preferences.enabled ? "OPT_IN_REQUIRED"
      : !notifications?.push_enabled || !notifications.reminders_enabled ? "NOTIFICATIONS_DISABLED"
      : !location ? "STARTING_LOCATION_REQUIRED"
      : !mode ? "TRANSPORTATION_MODE_REQUIRED"
      : !starting?.routingAuthorized ? "ROUTING_CONSENT_REQUIRED"
      : null;
    const travelInputVersion = outing.travel_input_version;
    if (reason || !effective || !location || !mode || !start || lat == null || lon == null) {
      return { view, reason: reason ?? "OUTING_UNAVAILABLE", start: null, inputs: null, travelInputVersion };
    }
    const inputs: TrustedTravelEstimateInputs = {
      userId: uid, outingId, transportationMode: mode,
      venueVersion: fingerprint([outingId, outing.selected_place_id, lat, lon]),
      startingLocationVersion: fingerprint([uid, effective.input_version, starting?.dependency]),
      outingScheduleVersion: fingerprint([outingId, start, outing.ends_at]),
    };
    return {
      view, reason: null, start, inputs, travelInputVersion,
      origin: { latitude: location.latitude, longitude: location.longitude },
      destination: { latitude: lat, longitude: lon },
    };
  }

  matches(estimate: TrustedTravelEstimate, inputs: TrustedTravelEstimateInputs, now: Date) {
    return estimate.userId === inputs.userId && estimate.outingId === inputs.outingId &&
      estimate.venueVersion === inputs.venueVersion && estimate.startingLocationVersion === inputs.startingLocationVersion &&
      estimate.outingScheduleVersion === inputs.outingScheduleVersion && estimate.transportationMode === inputs.transportationMode &&
      estimate.reference.length > 0 && estimate.reference.length <= 128 &&
      Number.isSafeInteger(estimate.durationSeconds) && estimate.durationSeconds >= 0 && estimate.durationSeconds <= 7 * 86_400 &&
      estimate.calculatedAt <= now && now.getTime() - estimate.calculatedAt.getTime() <= 15 * 60_000 &&
      estimate.expiresAt > now;
  }
}
