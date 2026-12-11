import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';

class CreationInfoSheet extends StatelessWidget {
  const CreationInfoSheet({super.key, required this.specialEvent});

  final bool specialEvent;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(l10n.creationInfo, style: context.texts.titleLarge),
        Text(
          specialEvent ? l10n.creationEventOnePlace : l10n.creationFixedHint,
        ),
        if (!specialEvent) ...[
          Text(l10n.creationVoteDeadlineHint),
          Text(l10n.creationVoteWinner),
          Text(l10n.creationVoteTie),
        ],
      ],
    );
  }
}
