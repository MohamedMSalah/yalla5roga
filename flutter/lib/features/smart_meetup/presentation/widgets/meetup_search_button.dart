import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_session.dart';
import '../providers/smart_meetup_provider.dart';
import 'meetup_primary_action.dart';

class MeetupSearchButton extends StatelessWidget {
  const MeetupSearchButton({
    super.key,
    required this.session,
    required this.provider,
    required this.onPressed,
  });

  final MeetupSession session;
  final SmartMeetupProvider provider;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: provider.preferences,
    builder: (context, _) {
      final options = provider.preferences;
      final canSearch =
          options.options == null || options.supports(session.preferences);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!canSearch && !options.loading && options.failure == null)
            Text(context.l10n.meetupGeographyUnavailable),
          if (options.failure != null && options.options == null)
            TextButton(
              onPressed: () => options.loadOptions(refresh: true),
              child: Text(context.l10n.retry),
            ),
          MeetupPrimaryAction(
            loading: provider.loading,
            onPressed: provider.loading || !canSearch ? null : onPressed,
            label: context.l10n.meetupFindAction,
          ),
        ],
      );
    },
  );
}
