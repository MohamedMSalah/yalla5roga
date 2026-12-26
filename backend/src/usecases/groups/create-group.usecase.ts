import { getAppDownloadUrl } from "../../config/notifications.js";
import type { IGroupRepository } from "../../repositories/groups/i-group.repository.js";
import { GroupRepository } from "../../repositories/groups/group.repository.js";
import type {
  CreateGroupInput,
  CreateGroupWithInvitationsResult,
  Group,
} from "../../types/groups/group.types.js";
import { ValidationError } from "../../utils/errors.js";

export class CreateGroupUseCase {
  constructor(
    private readonly groups: IGroupRepository = new GroupRepository(),
  ) {}

  async execute(input: CreateGroupInput): Promise<Group> {
    if (!input.name || !input.created_by) {
      throw new ValidationError("name and created_by are required");
    }

    const group = await this.groups.create(input);
    return { ...group, my_role: "owner" };
  }

  async executeWithInvitations(
    input: CreateGroupInput,
  ): Promise<CreateGroupWithInvitationsResult> {
    if (!input.name || !input.created_by) {
      throw new ValidationError("name and created_by are required");
    }
    if (this.groups.createWithInvitations) {
      const result = await this.groups.createWithInvitations(input);
      return {
        ...result,
        group: { ...result.group, my_role: "owner" },
      };
    }
    const group = await this.groups.create(input);
    return {
      group: { ...group, my_role: "owner" },
      replayed: false,
      invitations: {
        total: 0,
        registered_count: 0,
        unregistered_count: 0,
        app_download_url: getAppDownloadUrl(),
        items: [],
      },
      registeredInviteeIds: [],
    };
  }
}
