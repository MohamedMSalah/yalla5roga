import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'meetup_mode_option.dart';

class MeetupModeControl extends StatelessWidget {
  const MeetupModeControl({
    super.key,
    this.standalone = false,
    this.onGroup,
    this.onStandalone,
  });
  final bool standalone;
  final VoidCallback? onGroup, onStandalone;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: context.palette.surface,
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: context.palette.border),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MeetupModeOption(
            label: context.l10n.meetupGroupMode,
            icon: Icons.groups_outlined,
            selected: !standalone,
            onTap: onGroup,
          ),
          MeetupModeOption(
            label: context.l10n.meetupStandaloneMode,
            icon: Icons.person_pin_circle_outlined,
            selected: standalone,
            onTap: onStandalone,
          ),
        ],
      ),
    ),
  );
}
