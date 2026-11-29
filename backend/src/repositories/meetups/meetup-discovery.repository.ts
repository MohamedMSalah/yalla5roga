import type { meetup_discovery_batches, meetup_discovery_status, Prisma } from "@prisma/client";
import type { DiscoveryStage } from "../../types/meetups/meetup-discovery.js";

export class MeetupDiscoveryRepository {
  current(tx: Prisma.TransactionClient, meetup_session_id: string, requester_id: string) {
    return tx.meetup_discovery_searches.findFirst({
      where: { meetup_session_id, requester_id, superseded_at: null },
    });
  }

  latest(tx: Prisma.TransactionClient, search_id: string) {
    return tx.meetup_discovery_batches.findFirst({ where: { search_id }, orderBy: { sequence: "desc" } });
  }

  async supersedeForPreferences(tx: Prisma.TransactionClient, meetup_session_id: string) {
    const where = { meetup_session_id, superseded_at: null };
    const now = new Date();
    await tx.meetup_discovery_batches.updateMany({
      where: { search: where, status: "RUNNING" },
      data: { status: "CANCELLED", stage: "search_cancelled", finished_at: now },
    });
    await tx.meetup_discovery_searches.updateMany({
      where, data: { status: "SUPERSEDED", superseded_at: now },
    });
  }

  async finish(tx: Prisma.TransactionClient, batch: meetup_discovery_batches, status: meetup_discovery_status,
    stage: DiscoveryStage, data: Prisma.meetup_discovery_batchesUncheckedUpdateInput = {}) {
    return tx.meetup_discovery_batches.update({ where: { id: batch.id }, data: {
      ...data, status, stage, finished_at: new Date(),
    } });
  }

  async discover(tx: Prisma.TransactionClient, search_id: string, priorCount: number, placeIds: string[]) {
    if (!placeIds.length) return;
    await tx.meetup_discovery_places.createMany({ data: placeIds.map((place_id, index) => ({
      search_id, place_id, position: priorCount + index + 1,
    })) });
  }
}
