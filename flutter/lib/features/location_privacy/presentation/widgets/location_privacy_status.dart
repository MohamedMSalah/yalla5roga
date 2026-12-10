import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';

class LocationPrivacyStatus extends StatelessWidget {
  const LocationPrivacyStatus({
    super.key,
    required this.message,
    this.icon = Icons.info_outline,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(12),
    color: context.palette.surfaceMuted,
    radius: 14,
    child: Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(icon, color: context.palette.brandStrong, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: context.texts.bodySmall)),
        ],
      ),
    ),
  );
}
