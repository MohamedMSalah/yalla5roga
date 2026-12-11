import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/core/widgets/section_header.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/cards/group_bio_card.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_hero_card.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_history_links.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_info_actions_section.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_member_preview.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_page_chrome.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_personal_settings.dart';

class GroupInfoSections extends StatelessWidget {
  const GroupInfoSections({
    super.key,
    required this.group,
    required this.canParticipate,
    required this.outings,
    required this.role,
    required this.members,
    required this.membersKey,
    required this.onMembers,
    this.onEditName,
    this.onEditImage,
    required this.onSaveBio,
    required this.onInvite,
    required this.leaving,
    required this.deleting,
    required this.blockedMessage,
    required this.onMembershipAction,
    required this.loading,
  });

  final Group group;
  final bool canParticipate;
  final int? outings;
  final String? role;
  final List<GroupMember> members;
  final GlobalKey membersKey;
  final VoidCallback onMembers;
  final VoidCallback? onEditName;
  final VoidCallback? onEditImage;
  final Future<bool> Function(String)? onSaveBio;
  final VoidCallback onInvite;
  final bool leaving;
  final bool deleting;
  final String? blockedMessage;
  final VoidCallback onMembershipAction;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GroupPageList(
      children: [
        GroupHeroCard(
          group: group,
          compact: true,
          memberCount: group.acceptedMemberCount,
          outingCount: outings,
          role: role,
        ),
        const SizedBox(height: 14),
        SectionHeader(title: l10n.groupManagementTitle),
        const SizedBox(height: 8),
        if (onEditName != null)
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(l10n.groupName),
            onTap: onEditName,
          ),
        if (onEditImage != null)
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(l10n.changeGroupImage),
            onTap: onEditImage,
          ),
        GroupBioCard(bio: group.bio, onSave: onSaveBio),
        if (canParticipate) ...[
          const SizedBox(height: 14),
          GroupMemberPreview(
            key: membersKey,
            members: members,
            onView: onMembers,
            onInvite: onInvite,
          ),
          const SizedBox(height: 14),
          GroupHistoryLinks(
            groupId: group.id,
            canViewInvitations: canParticipate,
          ),
          const SizedBox(height: 14),
          GroupPersonalSettings(groupId: group.id),
          const SizedBox(height: 14),
          GroupInfoActionsSection(
            leaving: leaving,
            deleting: deleting,
            blockedMessage: blockedMessage,
            onAction: onMembershipAction,
          ),
        ] else if (loading) ...[
          const SizedBox(height: 14),
          const AppShimmer(
            child: ShimmerBone(width: double.infinity, height: 104, radius: 19),
          ),
        ],
      ],
    );
  }
}
