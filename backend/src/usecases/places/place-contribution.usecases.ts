import { createHash } from "node:crypto";
import { PlaceContributionRepository } from "../../repositories/places/place-contribution.repository.js";
import { isPlaceCurator } from "../../services/auth/place-curator.js";
import { ForbiddenError } from "../../utils/errors.js";
import type { Contribution, ContributionPage, Decision } from "../../validators/places/place-contribution.validator.js";

function requireCurator(uid: string) {
  if (!isPlaceCurator(uid)) throw new ForbiddenError("Place curator required");
}

export class PlaceContributionUseCases {
  constructor(private readonly repository = new PlaceContributionRepository()) {}

  submit(uid: string, input: Contribution) {
    // Varying punctuation, commentary or an ownership claim cannot bypass pending report deduplication.
    const identity = input.kind === "new_place"
      ? [input.name.normalize("NFKC").toLowerCase().replace(/[^\p{L}\p{N}]/gu, ""),
          input.latitude.toFixed(4), input.longitude.toFixed(4)]
      : input.kind === "duplicate" ? [input.placeId, input.duplicateOf].sort() : [input.placeId];
    const fingerprint = createHash("sha256").update(JSON.stringify([input.kind, ...identity])).digest("hex");
    return this.repository.submit(uid, input, fingerprint);
  }

  mine(uid: string, page: ContributionPage) { return this.repository.list(uid, page, false); }

  queue(uid: string, page: ContributionPage) {
    requireCurator(uid);
    return this.repository.list(uid, page, true);
  }

  decide(uid: string, id: string, decision: Decision) {
    requireCurator(uid);
    return this.repository.decide(uid, id, decision);
  }
}
