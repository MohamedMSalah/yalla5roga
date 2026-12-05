import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class MissingLocationsBanner extends StatelessWidget {
  const MissingLocationsBanner({
    super.key,
    required this.count,
    required this.onRequestSetup,
  });
  final int count;
  final VoidCallback onRequestSetup;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.meetupMissingCount(count)),
            TextButton.icon(
              onPressed: onRequestSetup,
              icon: const Icon(Icons.copy_outlined),
              label: Text(l10n.meetupCopyRequest),
            ),
          ],
        ),
      ),
    );
  }
}
