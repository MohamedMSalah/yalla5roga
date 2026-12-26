import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/section_header.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/cards/group_member_card.dart';

class GroupMembersSection extends StatelessWidget {
  const GroupMembersSection({
    super.key,
    required this.members,
    required this.canManage,
    required this.onAddMember,
    required this.onRemoveMember,
    this.canInvite = false,
    this.onReshareWhatsApp,
    this.onReshareAllUnregistered,
  });

  final List<GroupMember> members;
  final bool canManage;
  final bool canInvite;
  final VoidCallback onAddMember;
  final void Function(GroupMember member) onRemoveMember;
  final void Function(GroupMember member)? onReshareWhatsApp;
  final VoidCallback? onReshareAllUnregistered;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accepted = members.where((m) => !m.isPending).toList(growable: false);
    final pending = members.where((m) => m.isPending).toList(growable: false);
    final hasResharable = pending.any(
      (m) => m.isRegistered == false && (m.phone?.isNotEmpty ?? false),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.members,
          icon: Icons.people_outline,
          actionLabel: canInvite ? l10n.addPeople : null,
          onAction: canInvite ? onAddMember : null,
        ),
        Responsive.spaceSm.gapH,
        if (accepted.isEmpty)
          AppEmptyState(
            icon: Icons.person_off_outlined,
            message: l10n.nothingHere,
            compact: true,
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: accepted.length,
            itemBuilder: (context, index) {
              final person = accepted[index];
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == accepted.length - 1 ? 0 : 8.h,
                ),
                child: GroupMemberCard(
                  member: person,
                  canManage: canManage,
                  onRemove: () => onRemoveMember(person),
                ),
              );
            },
          ),
        if (pending.isNotEmpty) ...[
          Responsive.spaceMd.gapH,
          SectionHeader(
            title: '${l10n.pendingInvitationsTitle} (${l10n.n(pending.length)})',
            icon: Icons.mail_outline,
            actionLabel: hasResharable && onReshareAllUnregistered != null
                ? l10n.reshareOnWhatsApp
                : null,
            onAction: hasResharable ? onReshareAllUnregistered : null,
          ),
          Responsive.spaceSm.gapH,
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: pending.length,
            itemBuilder: (context, index) {
              final person = pending[index];
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == pending.length - 1 ? 0 : 8.h,
                ),
                child: GroupMemberCard(
                  member: person,
                  canManage: canManage,
                  onRemove: () => onRemoveMember(person),
                  onReshareWhatsApp: onReshareWhatsApp == null
                      ? null
                      : () => onReshareWhatsApp!(person),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
