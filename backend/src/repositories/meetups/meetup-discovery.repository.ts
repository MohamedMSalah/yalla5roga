import type { meetup_discovery_batches as BatchRow, meetup_discovery_searches as SearchRow, Prisma } from "@prisma/client";
import type { DiscoveryStage } from "../../types/meetups/meetup-discovery.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { meetupPreferencesBody } from "../../validators/meetups/meetup-preferences.validator.js";

export type DiscoverySearch = SearchRow;
export type DiscoveryBatch = BatchRow & { place_ids: string[]; failureCode?: string | null };
type BatchSelection = BatchRow & { meetup_discovery_results_via_search_id_batch_id: Array<{ place_id: string }>;
  meetup_calculations_ref?: { failure_code: string | null } | null };

const batchResults = {
  meetup_discovery_results_via_search_id_batch_id: { select: { place_id: true }, orderBy: { position: "asc" } },
} satisfies Prisma.meetup_discovery_batchesInclude;

export function projectDiscoveryBatch({ meetup_discovery_results_via_search_id_batch_id: rows,
  meetup_calculations_ref: calculation, ...batch }: BatchSelection): DiscoveryBatch {
  return { ...batch, place_ids: rows.map(row => row.place_id), failureCode: calculation?.failure_code };
}

export function discoveryConfiguration(search: DiscoverySearch) {
  const value = search.configuration_snapshot;
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    return { command: null, preferences: null, areaIds: [], requesterPreferences: false };
  }
  const result = meetupPreferencesBody.safeParse(value.preferences);
  const areaIds = Array.isArray(value.areaIds) ? value.areaIds.filter((id): id is string => typeof id === "string") : [];
  return { command: typeof value.command === "string" ? value.command : null,
    preferences: result.success ? result.data : null, areaIds, requesterPreferences: value.requesterPreferences === true };
}

export function discoverySearchPreferences(search: DiscoverySearch, fallback: MeetupPreferences): MeetupPreferences {
  const { preferences, areaIds, requesterPreferences } = discoveryConfiguration(search);
  return { ...(requesterPreferences && preferences ? preferences : fallback), areaIds };
}

export function saveDiscoveryConfiguration(command: string, { areaIds = [], ...preferences }: MeetupPreferences,
  requesterPreferences = false): Prisma.InputJsonObject {
  const { plannedMeetupAt, countryId, governorateIds, optimization, ...filters } = preferences;
  return { command, areaIds, ...(requesterPreferences && { requesterPreferences }), preferences: {
    ...filters, plannedMeetupAt: plannedMeetupAt?.toISOString() ?? null,
    ...(countryId && { countryId }), ...(governorateIds && { governorateIds }), ...(optimization && { optimization }),
  } };
}

export class MeetupDiscoveryRepository {
  current(tx: Prisma.TransactionClient, meetup_session_id: string, requester_id: string) {
    return tx.meetup_discovery_searches.findFirst({
      where: { meetup_session_id, requester_id, status: { not: "superseded" } }, orderBy: { created_at: "desc" },
    });
  }

  async currentForMember(tx: Prisma.TransactionClient, sessionId: string, uid: string, inputVersion: number) {
    const own = await this.current(tx, sessionId, uid);
    if (own?.input_version === inputVersion && own.status !== "expired" && own.expires_at > new Date()) return own;
    const shared = await tx.meetup_discovery_searches.findFirst({
      where: { meetup_session_id: sessionId, input_version: inputVersion, expires_at: { gt: new Date() },
        status: { in: ["running", "completed", "partial", "exhausted", "limit_reached"] } },
      orderBy: [{ created_at: "desc" }, { id: "desc" }],
    });
    return shared ?? own;
  }

  async latest(tx: Prisma.TransactionClient, search_id: string) {
    const row = await tx.meetup_discovery_batches.findFirst({
      where: { search_id }, orderBy: { sequence: "desc" },
      include: { ...batchResults, meetup_calculations_ref: { select: { failure_code: true } } },
    });
    return row && projectDiscoveryBatch(row);
  }

  async batches(tx: Prisma.TransactionClient, where: Prisma.meetup_discovery_batchesWhereInput) {
    const rows = await tx.meetup_discovery_batches.findMany({
      where, orderBy: { sequence: "asc" }, include: { ...batchResults, meetup_calculations_ref: true },
    });
    return rows.map(row => ({ batch: projectDiscoveryBatch(row), calculation: row.meetup_calculations_ref }));
  }

  async count(tx: Prisma.TransactionClient, searchId: string) {
    return tx.meetup_discovery_results.count({ where: { search_id: searchId } });
  }

  async supersedeForPreferences(tx: Prisma.TransactionClient, meetup_session_id: string) {
    const where = { meetup_session_id, status: { notIn: ["superseded", "expired"] } } satisfies Prisma.meetup_discovery_searchesWhereInput;
    const now = new Date();
    await tx.meetup_discovery_batches.updateMany({
      where: { meetup_discovery_searches_ref: { meetup_session_id }, status: { in: ["queued", "running"] } },
      data: { status: "cancelled", stage: "search_cancelled", finished_at: now, lease_token: null, lease_expires_at: null },
    });
    await tx.meetup_discovery_searches.updateMany({ where, data: { status: "superseded" } });
  }

  async finish(tx: Prisma.TransactionClient, batch: DiscoveryBatch, status: BatchRow["status"],
    stage: DiscoveryStage, data: Prisma.meetup_discovery_batchesUncheckedUpdateInput = {}) {
    return projectDiscoveryBatch(await tx.meetup_discovery_batches.update({ where: { id: batch.id }, data: {
      ...data, status, stage, finished_at: new Date(), lease_token: null, lease_expires_at: null,
    }, include: { ...batchResults, meetup_calculations_ref: { select: { failure_code: true } } } }));
  }

  async discover(tx: Prisma.TransactionClient, search_id: string, batch_id: string, priorCount: number,
    recommendations: ReadonlyArray<{ id: string; place_id: string }>) {
    if (!recommendations.length) return;
    await tx.meetup_discovery_results.createMany({ data: recommendations.map(({ id, place_id }, index) => ({
      search_id, batch_id, place_id, recommendation_id: id, position: priorCount + index + 1,
    })) });
  }
}
