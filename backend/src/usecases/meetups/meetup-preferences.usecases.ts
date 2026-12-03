import type { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { MeetupEventPublisher } from "../../services/meetups/meetup-event-publisher.js";
import {
  defaultMeetupPreferences, minimumRatings, OptimizationPriority, selectableBudgetLevels, type MeetupPreferences,
} from "../../types/meetups/meetup-preferences.js";
import type { MeetupSessionWorkflow } from "./meetup-session.usecases.js";
import type { MeetupOptimization, MeetupSession } from "../../types/meetups/meetup-session.js";
import { MeetupDiscoveryRepository } from "../../repositories/meetups/meetup-discovery.repository.js";

export class GetMeetupPreferencesUseCase {
  constructor(private readonly flow: MeetupSessionWorkflow) {}

  execute(uid: string, sessionId: string) {
    return this.flow.withSession(uid, sessionId,
      (tx, session) => this.flow.preferences.get(tx, session));
  }

  async filterOptions() {
    const [categories, cities] = await Promise.all([
      this.flow.preferences.filterOptions(prisma),
      this.flow.preferences.searchRegions(prisma),
    ]);
    return {
      categories, cities,
      budgetLevels: selectableBudgetLevels,
      minimumRatings,
      additionalPriorities: Object.values(OptimizationPriority),
      defaults: defaultMeetupPreferences(),
    };
  }
}

export class UpdateMeetupPreferencesUseCase {
  constructor(private readonly flow: MeetupSessionWorkflow, private readonly events = new MeetupEventPublisher(),
    private readonly discovery = new MeetupDiscoveryRepository()) {}

  execute(uid: string, sessionId: string, preferences: MeetupPreferences) {
    return this.replace(uid, sessionId, () => preferences, true);
  }

  updateLegacy(uid: string, sessionId: string, optimization: MeetupOptimization) {
    return this.flow.withSession(uid, sessionId, async (tx, session) => {
      await this.flow.preferences.updateOptimization(tx, sessionId, optimization);
      session = await this.flow.repository.get(tx, sessionId);
      return this.flow.resolve(tx, session, uid);
    }, { activeOnly: true, managerOnly: true });
  }

  reset(uid: string, sessionId: string) {
    return this.replace(uid, sessionId, current => ({
      ...defaultMeetupPreferences(), cityIds: current.cityIds,
    }), false);
  }

  private replace(uid: string, sessionId: string,
    edit: (current: MeetupPreferences) => MeetupPreferences, validateSelection: boolean) {
    return this.flow.withSession(uid, sessionId,
      (tx, session) => this.replaceInSession(tx, session, uid, edit, validateSelection),
      { activeOnly: true, managerOnly: true });
  }

  async replaceInSession(tx: Prisma.TransactionClient, session: MeetupSession, uid: string,
    edit: (current: MeetupPreferences) => MeetupPreferences, validateSelection: boolean) {
    const current = await this.flow.preferences.get(tx, session);
    const requested = edit(current);
    const next = {
      ...defaultMeetupPreferences(),
      ...requested,
      cityIds: [...requested.cityIds].sort(),
      categoryIds: [...requested.categoryIds].sort(),
      budgetLevels: [...requested.budgetLevels].sort(),
      additionalPriorities: [...requested.additionalPriorities].sort(),
    };
    if (validateSelection) {
      await this.flow.preferences.validateCities(tx, next.cityIds);
      await this.flow.preferences.validateCategories(tx, next.categoryIds);
    }
    if (JSON.stringify(current) === JSON.stringify(next)) return this.flow.resolve(tx, session, uid, current);

    await this.flow.preferences.replace(tx, session.id, next);
    const latest = await this.flow.repository.get(tx, session.id);
    const invalidated = latest.input_version === session.input_version
      ? await this.flow.repository.invalidateInputs(tx, session.id) : latest;
    await this.discovery.supersedeForPreferences(tx, session.id);
    await this.events.enqueuePreferencesChanged(tx, invalidated.id, invalidated.input_version);
    return this.flow.resolve(tx, invalidated, uid, next);
  }
}

export class ResetMeetupPreferencesUseCase {
  constructor(private readonly update: UpdateMeetupPreferencesUseCase) {}

  execute(uid: string, sessionId: string) {
    return this.update.reset(uid, sessionId);
  }
}
