import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';

class OutingManualInvites extends StatelessWidget {
  const OutingManualInvites({
    super.key,
    required this.urls,
    required this.onOpen,
  });

  final List<String> urls;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.whatsappInvites, style: context.texts.titleMedium),
          Text(l10n.sendEventInvitesManually),
          for (final url in urls)
            TextButton.icon(
              icon: const Icon(Icons.send_outlined),
              label: Text(l10n.digits('+${Uri.parse(url).pathSegments.first}')),
              onPressed: () => onOpen(url),
            ),
        ],
      ),
    );
  }
}
