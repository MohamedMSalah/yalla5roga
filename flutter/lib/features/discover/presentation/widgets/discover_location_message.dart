import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';

class DiscoverLocationMessage extends StatelessWidget {
  const DiscoverLocationMessage({super.key, required this.issue});

  final MapLocationIssue? issue;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final message = switch (issue) {
      MapLocationIssue.disabled => l10n.locationDisabled,
      MapLocationIssue.denied ||
      MapLocationIssue.deniedForever => l10n.locationPermissionDenied,
      MapLocationIssue.unavailable => l10n.couldNotGetLocation,
      null => null,
    };
    if (message == null) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < 48) return const SizedBox.shrink();
        return Material(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(Responsive.radiusMd),
          child: ListTile(
            dense: true,
            title: Semantics(liveRegion: true, child: Text(message)),
            onTap: issue == MapLocationIssue.deniedForever
                ? Geolocator.openAppSettings
                : null,
            subtitle: issue == MapLocationIssue.deniedForever
                ? Text(l10n.openAppSettings)
                : null,
          ),
        );
      },
    );
  }
}
