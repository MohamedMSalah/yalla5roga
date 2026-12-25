import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/group_details_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_l10n.dart';

import 'outing_info_style.dart';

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
              _StatusBadge(outing: outing, tied: tied),
              if (outing.occasion != OutingOccasion.none)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: style.surfaceMuted,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: style.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      outing.occasion.label(l10n),
                      style: style.type(
                        12,
                        color: style.secondary,
                        weight: FontWeight.w600,
                        height: 1.2,
                      ),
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
              primary: group?.name ?? l10n.outingParticipants,
              secondary: participantCount == null
                  ? null
                  : l10n.outingParticipantsCount(participantCount!),
              onTap: openGroup,
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.outing, required this.tied});

  final Outing outing;
  final bool tied;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = OutingInfoStyle(context);
    final palette = style.palette;

    final (IconData icon, Color bg, Color fg, Color border, String label) =
        switch ((tied && outing.status == OutingStatus.voting, outing.status)) {
          (true, _) => (
            Icons.balance_rounded,
            palette.warningSoft,
            palette.warning,
            palette.warning.withValues(alpha: 0.35),
            l10n.outingTieBadge,
          ),
          (false, OutingStatus.confirmed) => (
            Icons.check_circle_outline_rounded,
            palette.successSoft,
            palette.success,
            palette.success.withValues(alpha: 0.35),
            outing.statusLabel(l10n),
          ),
          (false, OutingStatus.voting) => (
            Icons.how_to_vote_outlined,
            palette.brandSoft,
            palette.brandStrong,
            palette.brandSoftBorder,
            outing.statusLabel(l10n),
          ),
          (false, OutingStatus.cancelled) => (
            Icons.cancel_outlined,
            palette.dangerSoft,
            palette.danger,
            palette.danger.withValues(alpha: 0.35),
            outing.statusLabel(l10n),
          ),
          (false, OutingStatus.past) => (
            Icons.history_rounded,
            palette.surfaceMuted,
            palette.textSecondary,
            palette.border,
            outing.statusLabel(l10n),
          ),
          (false, OutingStatus.draft) => (
            Icons.edit_note_rounded,
            palette.surfaceMuted,
            palette.textSecondary,
            palette.border,
            outing.statusLabel(l10n),
          ),
        };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: style.type(
                  12,
                  color: fg,
                  weight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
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
    this.onTap,
  });

  final IconData icon;
  final double iconSize;
  final String primary;
  final String? secondary;
  final Color? primaryColor;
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
          OutingIconBox(icon: icon, size: iconSize),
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
          if (onTap != null) ...[
            const SizedBox(width: OutingInfoStyle.compactSpacing),
            Icon(Icons.chevron_right_rounded, size: 20, color: style.muted),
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
