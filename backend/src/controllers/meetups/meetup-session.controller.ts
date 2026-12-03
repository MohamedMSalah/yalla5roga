import { ownerResponse } from "../users/saved-location.controller.js";
import type { Request, Response } from "express";
import { MeetupDiscoveryUseCases } from "../../usecases/meetups/meetup-discovery.usecases.js";
import { GetMeetupResultsUseCase, RefreshMeetupResultsUseCase } from "../../usecases/meetups/meetup-result.usecases.js";
import {
  CancelMeetupSessionUseCase,
  GetMeetupReadinessUseCase,
  GetMeetupSessionUseCase,
  MeetupSessionWorkflow,
  InitializeGroupMeetupUseCase,
} from "../../usecases/meetups/meetup-session.usecases.js";
import {
  GetMeetupPreferencesUseCase, ResetMeetupPreferencesUseCase, UpdateMeetupPreferencesUseCase,
} from "../../usecases/meetups/meetup-preferences.usecases.js";
import {
  AddManualParticipantUseCase,
  CreateStandaloneMeetupUseCase,
  ListStandaloneParticipantsUseCase,
  RemoveManualParticipantUseCase,
  UpdateManualParticipantUseCase,
} from "../../usecases/meetups/standalone-meetup.usecases.js";

const scope = (uid: string, req: Request) => ({ uid, sessionId: String(req.params.sessionId).toLowerCase() });
const searchId = (req: Request) => String(req.params.searchId).toLowerCase();

async function whileConnected<T>(res: Response, run: (signal: AbortSignal) => Promise<T>): Promise<T> {
  const disconnect = new AbortController();
  const closed = () => disconnect.abort();
  res.once("close", closed);
  if (res.destroyed) closed();
  try {
    return await run(disconnect.signal);
  } finally {
    res.off("close", closed);
  }
}

export class MeetupSessionController {
  constructor(flow = new MeetupSessionWorkflow()) {
    const initialize = new InitializeGroupMeetupUseCase(flow);
    const get = new GetMeetupSessionUseCase(flow);
    const results = new GetMeetupResultsUseCase(flow);
    const refreshResults = new RefreshMeetupResultsUseCase(results);
    const discovery = new MeetupDiscoveryUseCases(results);
    const readiness = new GetMeetupReadinessUseCase(get);
    const preferences = new UpdateMeetupPreferencesUseCase(flow);
    const getPreferences = new GetMeetupPreferencesUseCase(flow);
    const resetPreferences = new ResetMeetupPreferencesUseCase(preferences);
    const cancel = new CancelMeetupSessionUseCase(flow);
    const standalone = new CreateStandaloneMeetupUseCase(flow);
    const list = new ListStandaloneParticipantsUseCase(flow);
    const add = new AddManualParticipantUseCase(flow);
    const update = new UpdateManualParticipantUseCase(flow);
    const remove = new RemoveManualParticipantUseCase(flow);
    this.initialize = ownerResponse((uid, req) =>
      initialize.execute(uid, req.params.groupId as string, req.body?.outing_id ?? null));
    this.get = ownerResponse((uid, req) => get.execute(uid, req.params.sessionId as string));
    this.results = ownerResponse((uid, req) => results.execute(uid, req.params.sessionId as string));
    this.calculation = ownerResponse((uid, req) =>
      results.execute(uid, req.params.sessionId as string, req.params.calculationId as string));
    this.calculate = ownerResponse((uid, req, res) => whileConnected(res, signal =>
      refreshResults.execute(uid, req.params.sessionId as string, req.body?.after_batch_id?.toLowerCase(), signal)));
    this.startSearch = ownerResponse((uid, req) => discovery.start(scope(uid, req), req.body.idempotency_key,
      false, undefined, req.body.area_ids), 202);
    this.restartSearch = ownerResponse((uid, req) => discovery.start(scope(uid, req), req.body.idempotency_key,
      true, req.body.preferences, req.body.area_ids), 202);
    this.currentSearch = ownerResponse((uid, req) => discovery.status(scope(uid, req)));
    this.searchStatus = ownerResponse((uid, req) => discovery.status(scope(uid, req), searchId(req)));
    this.searchExpansion = ownerResponse((uid, req, res) => whileConnected(res, signal =>
      discovery.expansion(scope(uid, req), searchId(req), String(req.query.batch_id).toLowerCase(),
        signal, req.query.include_networks === "true")));
    this.searchResults = ownerResponse((uid, req) => discovery.accumulated(scope(uid, req), searchId(req),
      typeof req.query.batch_id === "string" ? req.query.batch_id.toLowerCase() : undefined));
    this.searchMore = ownerResponse((uid, req) => discovery.more(scope(uid, req), searchId(req),
      req.body.idempotency_key, req.body.after_batch_id.toLowerCase()), 202);
    this.cancelSearch = ownerResponse((uid, req) => discovery.cancel(scope(uid, req), searchId(req),
      req.body.batch_id.toLowerCase()));
    this.readiness = ownerResponse((uid, req) => readiness.execute(uid, req.params.sessionId as string));
    this.getPreferences = ownerResponse((uid, req) => getPreferences.execute(uid, req.params.sessionId as string));
    this.updatePreferences = ownerResponse((uid, req) =>
      preferences.execute(uid, req.params.sessionId as string, req.body));
    this.resetPreferences = ownerResponse((uid, req) => resetPreferences.execute(uid, req.params.sessionId as string));
    this.filterOptions = ownerResponse(() => getPreferences.filterOptions());
    this.legacyPreferences = ownerResponse((uid, req) =>
      preferences.updateLegacy(uid, req.params.sessionId as string, req.body.optimization));
    this.cancel = ownerResponse((uid, req) => cancel.execute(uid, req.params.sessionId as string));
    this.createStandalone = ownerResponse(uid => standalone.execute(uid));
    this.listParticipants = ownerResponse((uid, req) => list.execute(uid, req.params.sessionId as string));
    this.addParticipant = ownerResponse((uid, req) =>
      add.execute(uid, req.params.sessionId as string, req.body), 201);
    this.updateParticipant = ownerResponse((uid, req) =>
      update.execute(uid, req.params.sessionId as string, req.params.participantId as string, req.body));
    this.removeParticipant = ownerResponse((uid, req) =>
      remove.execute(uid, req.params.sessionId as string, req.params.participantId as string));
  }

  readonly initialize;
  readonly get;
  readonly results;
  readonly calculation;
  readonly calculate;
  readonly startSearch;
  readonly restartSearch;
  readonly currentSearch;
  readonly searchStatus;
  readonly searchExpansion;
  readonly searchResults;
  readonly searchMore;
  readonly cancelSearch;
  readonly readiness;
  readonly getPreferences;
  readonly updatePreferences;
  readonly resetPreferences;
  readonly filterOptions;
  readonly legacyPreferences;
  readonly cancel;
  readonly createStandalone;
  readonly listParticipants;
  readonly addParticipant;
  readonly updateParticipant;
  readonly removeParticipant;
}
