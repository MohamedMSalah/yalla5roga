import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../../domain/entities/outing_enums.dart';
import '../../outing_info_l10n.dart';
import '../../outing_l10n.dart';

class OutingStatusBadge extends StatelessWidget {
  const OutingStatusBadge(
    this.status, {
    super.key,
    this.tied = false,
    this.saved = false,
  });
  final OutingStatus? status;
  final bool tied, saved;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (icon, background, ink) = switch (status) {
      OutingStatus.confirmed => (Icons.check_rounded, p.successSoft, p.success),
      OutingStatus.voting when tied => (
        Icons.balance_rounded,
        p.warningSoft,
        p.warning,
      ),
      OutingStatus.voting => (Icons.how_to_vote_outlined, p.infoSoft, p.info),
      OutingStatus.cancelled => (Icons.cancel_outlined, p.dangerSoft, p.danger),
      OutingStatus.past => (
        Icons.history_rounded,
        p.surfaceMuted,
        p.textSecondary,
      ),
      OutingStatus.draft => (
        Icons.edit_note_rounded,
        p.surfaceMuted,
        p.textSecondary,
      ),
      null => (
        saved ? Icons.bookmark_outline : Icons.help_outline,
        p.surfaceMuted,
        p.textSecondary,
      ),
    };
    final label = tied && status == OutingStatus.voting
        ? l.outingTieBadge
        : status?.label(l) ?? (saved ? l.outingCardSaved : l.outingCardUnknown);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: ink),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: context.texts.labelMedium?.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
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
