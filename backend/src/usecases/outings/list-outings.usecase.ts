import { prisma } from "../../config/database.js";
import type { IOutingRepository } from "../../repositories/outings/i-outing.repository.js";
import { OutingRepository } from "../../repositories/outings/outing.repository.js";
import type { Outing } from "../../types/outings/outing.types.js";
import { readOutingFeedDetails } from "../../services/outings/outing-feed.js";

export class ListOutingsUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  execute(filters?: { groupId?: string; userId?: string }): Promise<Outing[]> {
    if (filters?.groupId) return this.outings.findByGroupId(filters.groupId, filters.userId);
    if (filters?.userId) return this.outings.findByUserId(filters.userId);
    return this.outings.findMany();
  }

  executeFeed(userId: string) {
    return prisma.$transaction(async tx => {
      const data = await this.outings.findByUserId(userId, tx);
      const voting_details = await readOutingFeedDetails(tx, data, userId);
      return { data, voting_details };
    }, { isolationLevel: "RepeatableRead" });
  }
}
