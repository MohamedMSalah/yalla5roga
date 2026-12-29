import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_avatar_stack.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/group_details_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_l10n.dart';

import 'outing_info_style.dart';
import 'cards/outing_status_badge.dart';

class OutingOverview extends StatelessWidget {
  const OutingOverview({
    super.key,
    required this.outing,
    required this.tied,
    required this.participantCount,
    required this.canOpenGroup,
  });

  final Outing outing;
  final bool tied;
  final int? participantCount;
  final bool canOpenGroup;

  @override
  Widget build(BuildContext context) {
    final group = context.select(
      (GroupsProvider store) => store.findById(outing.groupId ?? ''),
    );
    final l10n = context.l10n;
    final style = OutingInfoStyle(context);

    final dateText = outing.localizedDate(l10n).trim();
    final timeText = outing.localizedTime(l10n).trim();
    final scheduleParts = [
      if (dateText.isNotEmpty) dateText,
      if (timeText.isNotEmpty) timeText,
    ];
    final hasSchedule = scheduleParts.isNotEmpty;
    final openGroup = group != null && canOpenGroup
        ? () => Get.to(() => GroupDetailsPage(groupId: group.id))
        : null;

    return OutingInfoPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: OutingInfoStyle.compactSpacing,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutingStatusBadge(
                outing.statusKnown ? outing.status : null,
                tied: tied,
              ),
              DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: AppPalette.actionGradient,
                  borderRadius: BorderRadius.all(Radius.circular(999)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        outing.occasion != OutingOccasion.none
                            ? outing.occasion.label(l10n)
                            : outing.type == OutingType.specialEvent
                            ? l10n.specialEvent
                            : l10n.creationGroup,
                        style: style.type(
                          12,
                          color: Colors.white,
                          weight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Semantics(
            header: true,
            child: Text(
              outing.title,
              style: context.texts.headlineSmall?.copyWith(
                fontSize: 22,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: style.text,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: style.border),
          const SizedBox(height: 12),
          _OverviewInfoRow(
            icon: Icons.calendar_today_rounded,
            iconSize: 20,
            gradient: AppPalette.coralGradient,
            primary: hasSchedule
                ? scheduleParts.join(' · ')
                : l10n.outingDateUnscheduled,
            primaryColor: hasSchedule ? style.text : style.muted,
          ),
          if (group != null || participantCount != null) ...[
            const SizedBox(height: 10),
            _OverviewInfoRow(
              icon: Icons.groups_rounded,
              iconSize: 22,
              gradient: AppPalette.indigoGradient,
              primary: group?.name ?? l10n.outingParticipants,
              secondary: participantCount == null
                  ? null
                  : l10n.outingParticipantsCount(participantCount!),
              avatars: group?.acceptedRoster
                  .take(4)
                  .map((m) => m.avatar)
                  .toList(growable: false),
              onTap: openGroup,
            ),
          ],
        ],
      ),
    );
  }
}

class _OverviewInfoRow extends StatelessWidget {
  const _OverviewInfoRow({
    required this.icon,
    required this.iconSize,
    required this.primary,
    this.secondary,
    this.primaryColor,
    this.gradient,
    this.avatars,
    this.onTap,
  });

  final IconData icon;
  final double iconSize;
  final String primary;
  final String? secondary;
  final Color? primaryColor;
  final Gradient? gradient;
  final List<String>? avatars;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = OutingInfoStyle(context);
    final content = ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: OutingInfoStyle.iconContainerSize,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          OutingIconBox(icon: icon, size: iconSize, gradient: gradient),
          const SizedBox(width: OutingInfoStyle.itemSpacing),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  primary,
                  style: style.type(
                    14,
                    weight: FontWeight.w600,
                    color: primaryColor ?? style.text,
                  ),
                ),
                if (secondary != null && secondary!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    secondary!,
                    style: style.type(12.5, color: style.secondary),
                  ),
                ],
              ],
            ),
          ),
          if (avatars != null && avatars!.isNotEmpty) ...[
            const SizedBox(width: OutingInfoStyle.compactSpacing),
            AppAvatarStack(urls: avatars!, size: 26, maxVisible: 4),
          ],
          if (onTap != null) ...[
            const SizedBox(width: OutingInfoStyle.compactSpacing),
            Icon(context.chevronForward, size: 20, color: style.muted),
          ],
        ],
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OutingInfoStyle.innerRadius),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: OutingInfoStyle.buttonMinHeight,
          ),
          child: content,
        ),
      ),
    );
  }
}
