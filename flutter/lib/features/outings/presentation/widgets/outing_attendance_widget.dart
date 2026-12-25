import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/loading_indicator.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';

import 'outing_info_style.dart';

class OutingAttendanceWidget extends StatelessWidget {
  const OutingAttendanceWidget({
    super.key,
    required this.outing,
    required this.userId,
    this.onRetry,
  });

  final Outing outing;
  final String userId;
  final VoidCallback? onRetry;

  static const _options = [
    AttendanceStatus.going,
    AttendanceStatus.maybe,
    AttendanceStatus.notGoing,
  ];

  @override
  Widget build(BuildContext context) {
    final id = outing.id;
    final state = context.select((OutingsProvider store) {
      final votes = store.attendanceMapFor(id);
      return (
        eligible: store.isAttendanceParticipant(id, userId),
        busy: store.isSavingAttendance(id),
        changeable: store.canChangeAttendance(id, userId: userId),
        choice: votes[userId],
        going: votes.values
            .where((value) => value == AttendanceStatus.going)
            .length,
        maybe: votes.values
            .where((value) => value == AttendanceStatus.maybe)
            .length,
        notGoing: votes.values
            .where((value) => value == AttendanceStatus.notGoing)
            .length,
        unset: votes.values
            .where((value) => value == AttendanceStatus.unset)
            .length,
      );
    });
    final l10n = context.l10n;
    final style = OutingInfoStyle(context);
    final total = state.going + state.maybe + state.notGoing;
    final creator = userId == outing.createdById;
    final prompt = !state.eligible
        ? (onRetry == null
              ? l10n.outingRsvpPreview
              : l10n.outingRosterUnavailable)
        : creator
        ? l10n.youreIn
        : !state.changeable
        ? l10n.attendanceClosed
        : outing.groupId == null
        ? l10n.outingGuestPrompt
        : l10n.attendancePrompt;

    return OutingInfoPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: OutingInfoStyle.compactSpacing,
            runSpacing: 6,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.attendanceTitle,
                  style: style.type(16, weight: FontWeight.w700),
                ),
              ),
              if (state.eligible)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: style.surfaceMuted,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: style.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Text(
                      l10n.outingResponses(total),
                      style: style.type(
                        11.5,
                        color: style.secondary,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(prompt, style: style.type(13, color: style.secondary)),
          if (onRetry != null && !state.eligible)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: onRetry, child: Text(l10n.tryAgain)),
            ),
          if (state.eligible) ...[
            const SizedBox(height: OutingInfoStyle.itemSpacing),
            LayoutBuilder(
              builder: (context, limits) {
                final vertical =
                    limits.maxWidth < 260 ||
                    MediaQuery.textScalerOf(context).scale(13) > 20;
                final items = [
                  for (final status in _options)
                    _RsvpOption(
                      status: status,
                      label: switch (status) {
                        AttendanceStatus.going => l10n.imIn,
                        AttendanceStatus.maybe => l10n.maybe,
                        _ => l10n.notIn,
                      },
                      selected: state.choice == status,
                      loading: state.busy && state.choice == status,
                      changeable: state.changeable,
                      onTap:
                          !state.changeable ||
                              state.busy ||
                              state.choice == status
                          ? null
                          : () => context.read<OutingsProvider>().setAttendance(
                              id,
                              userId,
                              status,
                            ),
                    ),
                ];
                if (vertical) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0)
                          const SizedBox(height: OutingInfoStyle.compactSpacing),
                        items[i],
                      ],
                    ],
                  );
                }
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0)
                          const SizedBox(width: OutingInfoStyle.compactSpacing),
                        Expanded(child: items[i]),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: OutingInfoStyle.itemSpacing),
            DecoratedBox(
              decoration: BoxDecoration(
                color: style.dark ? style.surfaceMuted : style.background,
                borderRadius: BorderRadius.circular(
                  OutingInfoStyle.innerRadius,
                ),
                border: Border.all(color: style.border),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 4,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Statistic(
                        Icons.check_circle_outline_rounded,
                        state.going,
                        l10n.votedGoing,
                        style.success,
                      ),
                    ),
                    _divider(style),
                    Expanded(
                      child: _Statistic(
                        Icons.help_outline_rounded,
                        state.maybe,
                        l10n.maybe,
                        style.warning,
                      ),
                    ),
                    _divider(style),
                    Expanded(
                      child: _Statistic(
                        Icons.cancel_outlined,
                        state.notGoing,
                        l10n.notIn,
                        style.danger,
                      ),
                    ),
                    _divider(style),
                    Expanded(
                      child: _Statistic(
                        Icons.schedule_rounded,
                        state.unset,
                        l10n.noResponse,
                        style.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _divider(OutingInfoStyle style) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Container(width: 1, height: 36, color: style.border),
  );
}

class _RsvpOption extends StatelessWidget {
  const _RsvpOption({
    required this.status,
    required this.label,
    required this.selected,
    required this.loading,
    required this.changeable,
    this.onTap,
  });

  final AttendanceStatus status;
  final String label;
  final bool selected;
  final bool loading;
  final bool changeable;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = OutingInfoStyle(context);
    final palette = style.palette;
    final corners = BorderRadius.circular(OutingInfoStyle.buttonRadius);

    final (Color selectedBg, Color selectedFg, IconData selectedIcon, IconData unselectedIcon) =
        switch (status) {
          AttendanceStatus.going => (
            palette.successSoft,
            palette.success,
            Icons.check_circle_rounded,
            Icons.check_circle_outline_rounded,
          ),
          AttendanceStatus.maybe => (
            palette.warningSoft,
            palette.warning,
            Icons.help_rounded,
            Icons.help_outline_rounded,
          ),
          _ => (
            palette.dangerSoft,
            palette.danger,
            Icons.cancel_rounded,
            Icons.cancel_outlined,
          ),
        };

    final bg = selected
        ? selectedBg
        : (style.dark ? style.surfaceMuted : style.background);
    final borderColor = selected ? selectedFg : style.border;
    final fg = selected ? selectedFg : style.text;
    final iconColor = selected ? selectedFg : style.secondary;
    final opacity = !changeable && !selected ? 0.6 : 1.0;

    return Semantics(
      selected: selected,
      enabled: onTap != null,
      button: true,
      child: Opacity(
        opacity: opacity,
        child: Material(
          color: Colors.transparent,
          borderRadius: corners,
          child: InkWell(
            onTap: onTap,
            borderRadius: corners,
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.press),
              curve: AppMotion.settle,
              constraints: const BoxConstraints(
                minHeight: OutingInfoStyle.buttonMinHeight,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: corners,
                border: Border.all(
                  color: borderColor,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading)
                    LoadingIndicator(
                      size: 18,
                      strokeWidth: 2,
                      color: fg,
                    )
                  else
                    Icon(
                      selected ? selectedIcon : unselectedIcon,
                      size: 18,
                      color: iconColor,
                    ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: style.type(
                        13,
                        color: fg,
                        weight: selected ? FontWeight.w700 : FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Statistic extends StatelessWidget {
  const _Statistic(this.icon, this.total, this.label, this.color);

  final IconData icon;
  final int total;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = OutingInfoStyle(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 4),
          Text(
            context.l10n.n(total),
            style: style
                .type(16, color: style.text, weight: FontWeight.w700, height: 1.15)
                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style.type(
              11,
              color: style.secondary,
              weight: FontWeight.w500,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon + label helpers for attendance lists.
class AttendanceDisplay {
  const AttendanceDisplay._();

  static IconData icon(AttendanceStatus status) {
    return switch (status) {
      AttendanceStatus.going => Icons.check,
      AttendanceStatus.notGoing => Icons.close,
      AttendanceStatus.maybe => Icons.help_outline,
      AttendanceStatus.unset => Icons.help_outline,
    };
  }

  static Color color(AttendanceStatus status, Color muted) {
    return switch (status) {
      AttendanceStatus.going => const Color(0xFF059669),
      AttendanceStatus.notGoing => AppColors.rose600,
      AttendanceStatus.maybe => AppColors.amber700,
      AttendanceStatus.unset => muted,
    };
  }

  static String label(AttendanceStatus status, L10n l10n) {
    return switch (status) {
      AttendanceStatus.going => '✓ ${l10n.imIn}',
      AttendanceStatus.notGoing => '✕ ${l10n.notIn}',
      AttendanceStatus.maybe => '? ${l10n.maybe}',
      AttendanceStatus.unset => l10n.noResponse,
    };
  }
}
