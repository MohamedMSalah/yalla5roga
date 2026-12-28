import { DepartureReminderRepository, type DepartureReminderPreferencePatch } from "../../repositories/notifications/departure-reminder.repository.js";
import { LocationPrivacyRepository } from "../../repositories/users/location-privacy.repository.js";
import { DepartureReminderEligibilityPolicy, fingerprint } from "../../services/notifications/departure-reminder-eligibility.policy.js";
import type { TrustedTravelEstimateSource } from "../../types/routing/trusted-travel-estimate.js";
import { NotFoundError } from "../../utils/errors.js";
import { DepartureTravelEstimate } from "../../services/notifications/departure-travel-estimate.js";

export class GetDepartureReminderPreferencesUseCase {
  constructor(private readonly repository = new DepartureReminderRepository()) {}
  execute(uid: string) {
    return this.repository.transaction(tx => this.repository.preferences(tx, uid));
  }
}

export class UpdateDepartureReminderPreferencesUseCase {
  constructor(private readonly repository = new DepartureReminderRepository(), private readonly users = new LocationPrivacyRepository()) {}
  execute(uid: string, patch: DepartureReminderPreferencePatch) {
    return this.repository.transaction(async tx => {
      if (!(await this.users.lockUsers(tx, [uid], true)).length) throw new NotFoundError("User");
      const current = await this.repository.preferences(tx, uid);
      if ((patch.enabled === undefined || current.enabled === patch.enabled) &&
          (patch.preparation_buffer_minutes === undefined || current.preparation_buffer_minutes === patch.preparation_buffer_minutes)) return current;
      return this.repository.savePreferences(tx, uid, patch);
    });
  }
}

export class ScheduleDepartureReminderUseCase {
  constructor(
    private readonly repository = new DepartureReminderRepository(),
    private readonly policy = new DepartureReminderEligibilityPolicy(repository),
    private readonly estimates: TrustedTravelEstimateSource = new DepartureTravelEstimate(),
    private readonly users = new LocationPrivacyRepository(),
  ) {}

  async execute(uid: string, outingId: string, schedule: boolean) {
    const evaluation = await this.repository.transaction(async tx => {
      if (!(await this.users.lockUsers(tx, [uid], false)).length) throw new NotFoundError("User");
      const now = new Date();
      const current = await this.repository.current(tx, outingId, uid);
      return { ...await this.policy.resolve(tx, uid, outingId, now), current, now };
    });
    const { view, reason, start, inputs, origin, destination, travelInputVersion, current, now } = evaluation;
    const unavailable = (code: string) => ({
      ...view, status: code, estimated_journey_seconds: null, suggested_departure_at: null, scheduled_send_at: null,
    });
    if (!inputs || !start || !origin || !destination || reason) return unavailable(reason ?? "OUTING_UNAVAILABLE");
    if (current?.status === "sent") return unavailable("ALREADY_SENT");
    const inputFingerprint = fingerprint([inputs, view.preparation_buffer_minutes, travelInputVersion]);
    const scheduledView = (row: { transport_mode: string; duration_seconds: number; scheduled_send_at: Date }) => ({
      ...view, transportation_mode: row.transport_mode, status: "SCHEDULED", estimated_journey_seconds: row.duration_seconds,
      suggested_departure_at: new Date(start.getTime() - row.duration_seconds * 1000), scheduled_send_at: row.scheduled_send_at,
    });
    if (current?.input_fingerprint === inputFingerprint && current.status === "pending" && current.scheduled_send_at > now) {
      return scheduledView(current);
    }
    if (this.estimates.available?.() === false) return unavailable("ROUTING_UNAVAILABLE");
    const estimate = await this.estimates.find(inputs, origin, destination);
    return this.repository.transaction(async tx => {
      if (!(await this.users.lockUsers(tx, [uid], schedule)).length) throw new NotFoundError("User");
      const checkedAt = new Date();
      const latest = await this.policy.resolve(tx, uid, outingId, checkedAt);
      const latestFingerprint = fingerprint([latest.inputs, latest.view.preparation_buffer_minutes, latest.travelInputVersion]);
      if (latest.reason || latestFingerprint !== inputFingerprint) return unavailable(latest.reason ?? "ESTIMATE_UNAVAILABLE");
      if (!estimate || !this.policy.matches(estimate, inputs, checkedAt)) return unavailable("ESTIMATE_UNAVAILABLE");
      const departure = new Date(start.getTime() - estimate.durationSeconds * 1000);
      const sendAt = new Date(departure.getTime() - view.preparation_buffer_minutes * 60_000);
      if (sendAt <= checkedAt) {
        if (schedule && current) await this.repository.clear(tx, outingId, uid);
        return unavailable("DEPARTURE_PASSED");
      }
      if (schedule) await this.repository.save(tx, outingId, uid, {
        scheduled_send_at: sendAt, input_fingerprint: inputFingerprint,
        deduplication_key: fingerprint(["departure", inputFingerprint, checkedAt]), duration_seconds: estimate.durationSeconds,
        preparation_minutes: view.preparation_buffer_minutes, transport_mode: estimate.transportationMode,
        travel_input_version: travelInputVersion,
      });
      return {
        ...view, transportation_mode: estimate.transportationMode, status: schedule ? "SCHEDULED" : "AVAILABLE", estimated_journey_seconds: estimate.durationSeconds,
        suggested_departure_at: departure, scheduled_send_at: schedule ? sendAt : null,
      };
    });
  }
}

export class InvalidateDepartureReminderUseCase {
  constructor(
    private readonly repository = new DepartureReminderRepository(),
    private readonly policy = new DepartureReminderEligibilityPolicy(repository),
    private readonly users = new LocationPrivacyRepository(),
  ) {}
  execute(uid: string, outingId: string) {
    return this.repository.transaction(async tx => {
      if (!(await this.users.lockUsers(tx, [uid], true)).length) throw new NotFoundError("User");
      await this.policy.requireAccess(tx, uid, outingId, true);
      await this.repository.clear(tx, outingId, uid);
      return null;
    });
  }
}
