import { Router, type RequestHandler } from "express";
import { z } from "zod";
import { authMiddleware } from "../../middleware/auth.middleware.js";
import { validate } from "../../middleware/validate.middleware.js";
import { limitMeetupSearchCommands } from "../../middleware/meetup-search-rate-limit.middleware.js";
import { MeetupSessionController } from "../../controllers/meetups/meetup-session.controller.js";
import { addManualParticipantBody, updateManualParticipantBody } from "../../validators/meetups/standalone-meetup.validator.js";
import { meetupAreaIds, meetupPreferencesBody } from "../../validators/meetups/meetup-preferences.validator.js";
import { meetupOptimizations } from "../../types/meetups/meetup-session.js";

const params = z.object({ sessionId: z.uuid() });
const empty = z.strictObject({}).optional();
const noInputs = validate({ params, body: empty, query: empty });
const path = "/api/smart-meetups/:sessionId";
const participants = path + "/participants";
const participant = participants + "/:participantId";
const participantParams = params.extend({ participantId: z.uuid() });
const searchPath = path + "/searches";
const search = searchPath + "/:searchId";
const searchParams = params.extend({ searchId: z.uuid() });
const searchKey = z.string().min(1).max(128).regex(/^[A-Za-z0-9_.:-]+$/);

export function createMeetupRoutes(auth: RequestHandler = authMiddleware) {
  const router = Router();
  const controller = new MeetupSessionController();
  const limitSearch = limitMeetupSearchCommands();
  router.post("/api/groups/:groupId/smart-meetup", auth, validate({
    params: z.object({ groupId: z.uuid() }), query: empty,
    body: z.strictObject({ outing_id: z.uuid().optional() }).optional(),
  }), controller.initialize);
  router.post("/api/smart-meetups/standalone", auth, validate({ body: empty, query: empty }), controller.createStandalone);
  router.get("/api/smart-meetups/filter-options", auth, validate({ body: empty, query: empty }), controller.filterOptions);
  router.get(participants, auth, noInputs, controller.listParticipants);
  router.post(participants, auth, validate({
    params, query: empty, body: addManualParticipantBody,
  }), controller.addParticipant);
  router.patch(participant, auth, validate({
    params: participantParams, query: empty, body: updateManualParticipantBody,
  }), controller.updateParticipant);
  router.delete(participant, auth, validate({
    params: participantParams, query: empty, body: empty,
  }), controller.removeParticipant);
  router.get(path + "/results", auth, noInputs, controller.results);
  router.post(searchPath, auth, validate({
    params, query: empty, body: z.strictObject({ idempotency_key: searchKey, area_ids: meetupAreaIds.optional() }),
  }), limitSearch, controller.startSearch);
  router.get(searchPath + "/current", auth, noInputs, controller.currentSearch);
  router.post(searchPath + "/restart", auth, validate({
    params, query: empty, body: z.strictObject({ idempotency_key: searchKey, preferences: meetupPreferencesBody.optional(),
      area_ids: meetupAreaIds.optional() }),
  }), limitSearch, controller.restartSearch);
  router.get(search, auth, validate({ params: searchParams, body: empty, query: empty }), controller.searchStatus);
  router.get(search + "/expansion", auth, validate({
    params: searchParams, body: empty, query: z.strictObject({
      batch_id: z.uuid(), include_networks: z.enum(["true", "false"]).optional(),
    }),
  }), controller.searchExpansion);
  router.get(search + "/results", auth, validate({
    params: searchParams, body: empty, query: z.strictObject({ batch_id: z.uuid().optional() }),
  }), controller.searchResults);
  router.post(search + "/more", auth, validate({
    params: searchParams, query: empty, body: z.strictObject({ idempotency_key: searchKey, after_batch_id: z.uuid() }),
  }), limitSearch, controller.searchMore);
  router.post(search + "/cancel", auth, validate({
    params: searchParams, body: z.strictObject({ batch_id: z.uuid() }), query: empty,
  }), controller.cancelSearch);
  router.post(path + "/calculate", auth, validate({
    params, query: empty, body: z.strictObject({ after_batch_id: z.uuid().optional() }).optional(),
  }), limitSearch, controller.calculate);
  router.get(path + "/calculations/:calculationId", auth, validate({
    params: params.extend({ calculationId: z.uuid() }), query: empty, body: empty,
  }), controller.calculation);
  router.get(path, auth, noInputs, controller.get);
  router.get(path + "/readiness", auth, noInputs, controller.readiness);
  router.post(path + "/refresh", auth, noInputs, controller.get);
  router.get(path + "/preferences", auth, noInputs, controller.getPreferences);
  router.put(path + "/preferences", auth, validate({
    params, query: empty, body: meetupPreferencesBody,
  }), controller.updatePreferences);
  router.post(path + "/preferences/reset", auth, noInputs, controller.resetPreferences);
  router.patch(path + "/preferences", auth, validate({
    params, query: empty, body: z.strictObject({ optimization: z.enum(meetupOptimizations) }),
  }), controller.legacyPreferences);
  router.delete(path, auth, noInputs, controller.cancel);

  return router;
}

export default createMeetupRoutes();
