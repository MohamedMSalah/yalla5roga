import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_results.dart';

class MeetupTravelReadout extends StatelessWidget {
  const MeetupTravelReadout({super.key, required this.estimate});
  final MeetupTravelEstimate? estimate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final seconds = estimate?.seconds, meters = estimate?.meters;
    return Wrap(
      spacing: AppSpacing.compact,
      runSpacing: AppSpacing.xs,
      children: [
        Text(
          l10n.meetupEstimatedTime(
            seconds == null
                ? l10n.routePreviewNoEstimate
                : l10n.routePreviewMinutes((seconds / 60).ceil()),
          ),
          style: context.texts.bodySmall,
        ),
        Text(
          l10n.meetupEstimatedRoadDistance(
            meters == null
                ? l10n.routePreviewNoEstimate
                : l10n.routePreviewMeters(meters.round()),
          ),
          style: context.texts.bodySmall,
        ),
      ],
    );
  }
}
