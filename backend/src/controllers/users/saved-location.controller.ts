import { span } from "../../monitoring/tracing.js";
import type { Request, RequestHandler, Response } from "express";
import { publishCurrentUserLocationChange } from "../../realtime/data-changes.js";
import type { ISavedLocationRepository } from "../../repositories/users/i-saved-location.repository.js";
import { SavedLocationRepository } from "../../repositories/users/saved-location.repository.js";
import { EffectiveStartingLocationResolver } from "../../services/users/effective-starting-location-resolver.js";
import {
  ClearDefaultStartingLocationUseCase,
  CreateSavedLocationUseCase,
  DeleteSavedLocationUseCase,
  GetDefaultStartingLocationUseCase,
  GetSavedLocationUseCase,
  ListSavedLocationsUseCase,
  SetDefaultStartingLocationUseCase,
  UpdateSavedLocationUseCase,
} from "../../usecases/users/saved-locations.usecases.js";
import { UnauthorizedError } from "../../utils/errors.js";

export function ownerResponse(
  action: (userId: string, req: Request, res: Response) => Promise<unknown>,
  status = 200,
): RequestHandler {
  return async (req, res, next) => {
    res.set("Cache-Control", "private, no-store");
    try {
      if (!req.user?.uid) throw new UnauthorizedError();
      const uid = req.user.uid;
      const data = await span("controller", "ownerResponse", () => span("usecase","execute", () => action(uid, req, res)));
      if (!res.destroyed) res.status(status).json({ success: true, data: data ?? null });
    } catch (error) {
      next(error);
    }
  };
}

export function ownerLocationMutation(
  action: (userId: string, req: Request) => Promise<unknown>,
  status = 200,
): RequestHandler {
  return ownerResponse(async (userId, req) => {
    const result = await action(userId, req);
    publishCurrentUserLocationChange(userId, req.params.groupId as string | undefined);
    return result;
  }, status);
}

export class SavedLocationController {
  readonly create: RequestHandler;
  readonly list: RequestHandler;
  readonly get: RequestHandler;
  readonly update: RequestHandler;
  readonly delete: RequestHandler;
  readonly getDefault: RequestHandler;
  readonly setDefault: RequestHandler;
  readonly clearDefault: RequestHandler;
  readonly setPersonalDefault: RequestHandler;
  readonly deleteWithDefault: RequestHandler;

  constructor(repository: ISavedLocationRepository = new SavedLocationRepository()) {
    const create = new CreateSavedLocationUseCase(repository);
    const list = new ListSavedLocationsUseCase(repository);
    const get = new GetSavedLocationUseCase(repository);
    const update = new UpdateSavedLocationUseCase(repository);
    const remove = new DeleteSavedLocationUseCase(repository);
    const getDefault = new GetDefaultStartingLocationUseCase(new EffectiveStartingLocationResolver(repository));
    const setDefault = new SetDefaultStartingLocationUseCase(repository);
    const clearDefault = new ClearDefaultStartingLocationUseCase(repository);

    this.create = ownerLocationMutation((uid, req) => create.execute(uid, req.body), 201);
    this.list = ownerResponse((uid) => list.execute(uid));
    this.get = ownerResponse((uid, req) => get.execute(uid, locationId(req)));
    this.update = ownerLocationMutation((uid, req) => update.execute(uid, locationId(req), req.body));
    this.delete = ownerLocationMutation((uid, req) => remove.execute(uid, locationId(req)));
    this.getDefault = ownerResponse((uid) => getDefault.execute(uid));
    this.setDefault = ownerLocationMutation((uid, req) => setDefault.execute(uid, req.body));
    this.clearDefault = ownerLocationMutation((uid) => clearDefault.execute(uid));
    this.setPersonalDefault = ownerLocationMutation(async (uid, req) => {
      const defaultLocation = await setDefault.execute(uid, { source: "saved_location", referenceId: req.body.locationId });
      return { defaultLocationId: defaultLocation.reference_id, defaultLocation };
    });
    this.deleteWithDefault = ownerLocationMutation(async (uid, req) => {
      await remove.execute(uid, locationId(req));
      const defaultLocation = await getDefault.execute(uid);
      return { defaultLocationId: defaultLocation?.source === "saved_location" ? defaultLocation.reference_id : null, defaultLocation };
    });
  }
}

function locationId(req: Request) {
  return (req.params.locationId ?? req.params.id) as string;
}
