import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_preferences.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/applied_preferences_bar.dart';

class AppliedMeetupPreferencesSheet extends StatelessWidget {
  const AppliedMeetupPreferencesSheet({
    super.key,
    required this.preferences,
    required this.options,
    required this.areaIds,
  });

  final MeetupPreferences preferences;
  final MeetupFilterOptions? options;
  final Set<String> areaIds;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.sm,
    children: [
      Text(context.l10n.meetupPreferences, style: context.texts.titleLarge),
      AppliedPreferencesBar(
        preferences: preferences,
        options: options,
        areaIds: areaIds,
      ),
    ],
  );
}
