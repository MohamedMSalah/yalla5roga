import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';

Future<void> showMeetupInformation(BuildContext context) =>
    AppBottomSheet.show<void>(
      context: context,
      builder: (_) => const MeetupInformationSheet(),
    );

class MeetupInformationSheet extends StatelessWidget {
  const MeetupInformationSheet({super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.route_rounded, size: 32, color: context.palette.brandStrong),
      const SizedBox(height: 12),
      Text(context.l10n.smartMeetup, style: context.texts.titleLarge),
      const SizedBox(height: 8),
      Text(context.l10n.meetupBalancedHint),
      const SizedBox(height: 12),
      Text(context.l10n.meetupTravelVisibility),
      const SizedBox(height: 8),
      Text(context.l10n.meetupApproximateHint),
    ],
  );
}
