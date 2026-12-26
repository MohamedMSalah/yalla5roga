import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/core/widgets/app_badge.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/user_avatar.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';

class GroupMemberCard extends StatelessWidget {
  const GroupMemberCard({
    super.key,
    required this.member,
    required this.canManage,
    this.onRemove,
    this.onReshareWhatsApp,
  });

  final GroupMember member;
  final bool canManage;
  final VoidCallback? onRemove;
  final VoidCallback? onReshareWhatsApp;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final rawName = member.name.isNotEmpty
        ? member.name
        : (member.phone != null && member.phone!.isNotEmpty
              ? MemberDisplayName.resolve(member)
              : (member.phoneMasked ?? l10n.pendingInvitationStatus));
    final visiblePhone = (member.phone != null && member.phone!.isNotEmpty)
        ? member.phone
        : (member.phoneMasked != null && member.phoneMasked!.isNotEmpty
              ? member.phoneMasked
              : null);
    final pendingStatusLabel = switch (member.isRegistered) {
      true => l10n.pendingRegisteredAwaitingResponse,
      false => l10n.pendingUnregisteredAwaitingSignup,
      null => l10n.pendingAwaitingAcceptance,
    };

    return AppCard(
      radius: 16,
      child: Row(
        children: [
          UserAvatar(url: member.avatar, size: Responsive.avatarMd),
          12.gapW,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.digits(rawName),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: Responsive.fontBody,
                  ),
                ),
                if (visiblePhone != null &&
                    (!member.isPending || visiblePhone != rawName))
                  Text(
                    l10n.digits(visiblePhone),
                    style: TextStyle(color: palette.textMuted, fontSize: 10.sp),
                  ),
                Responsive.spaceXs.gapH,
                Wrap(
                  spacing: Responsive.spaceXs,
                  runSpacing: Responsive.spaceXs,
                  children: [
                    if (!member.isPending)
                      AppBadge(
                        label: member.role == GroupRole.owner
                            ? l10n.owner
                            : l10n.member,
                        color: palette.brandSoft,
                        textColor: palette.brandStrong,
                      ),
                    AppBadge(
                      label: member.isPending
                          ? pendingStatusLabel
                          : l10n.acceptedInvitationStatus,
                      color: member.isPending
                          ? (member.isRegistered == false
                                ? palette.warningSoft
                                : palette.surfaceMuted)
                          : palette.brandSoft,
                      textColor: member.isPending
                          ? (member.isRegistered == false
                                ? palette.warning
                                : palette.textSecondary)
                          : palette.brandStrong,
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (member.isPending &&
              member.isRegistered == false &&
              onReshareWhatsApp != null &&
              member.phone != null &&
              member.phone!.isNotEmpty)
            IconButton(
              tooltip: l10n.reshareOnWhatsApp,
              onPressed: onReshareWhatsApp,
              icon: Icon(Icons.share_outlined, color: palette.brandStrong),
            ),
          if (canManage && member.role != GroupRole.owner)
            IconButton(
              tooltip: member.isPending
                  ? l10n.revokeInvitation
                  : l10n.removeMember,
              onPressed: onRemove,
              icon: Icon(
                Icons.remove_circle_outline,
                color: context.colors.error,
              ),
            ),
        ],
      ),
    );
  }
}
