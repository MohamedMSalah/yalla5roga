import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_session.dart';

class MeetupReadinessHeader extends StatelessWidget {
  const MeetupReadinessHeader({super.key, required this.summary});
  final MeetupReadinessSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.meetupReadyCount(summary.usable, summary.intended),
          style: context.texts.bodySmall?.copyWith(
            color: context.palette.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: summary.intended == 0 ? 0 : summary.usable / summary.intended,
          minHeight: 4,
          borderRadius: BorderRadius.circular(8),
          color: context.palette.brandStrong,
          backgroundColor: context.palette.brandSoft,
          semanticsLabel: l10n.meetupReadyCount(
            summary.usable,
            summary.intended,
          ),
        ),
      ],
    );
  }
}
