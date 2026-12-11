import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_session.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/smart_meetup_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_search_button.dart';

class QuickMeetupSearchFooter extends StatelessWidget {
  const QuickMeetupSearchFooter({
    super.key,
    required this.session,
    required this.provider,
    required this.onPressed,
  });

  final MeetupSession session;
  final SmartMeetupProvider provider;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
          child: MeetupSearchButton(
            session: session,
            provider: provider,
            onPressed: onPressed,
          ),
        ),
      ),
    ),
  );
}
