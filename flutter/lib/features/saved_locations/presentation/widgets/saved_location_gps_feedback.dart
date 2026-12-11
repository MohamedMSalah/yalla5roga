import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';

class SavedLocationGpsFeedback extends StatelessWidget {
  const SavedLocationGpsFeedback({super.key, required this.issue});

  final MapLocationIssue issue;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final message = switch (issue) {
      MapLocationIssue.disabled => l.locationDisabled,
      MapLocationIssue.denied => l.locationPermissionDenied,
      MapLocationIssue.deniedForever => l.savedLocationPermissionSettings,
      MapLocationIssue.unavailable => l.couldNotGetLocation,
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (issue == MapLocationIssue.deniedForever)
            TextButton(
              onPressed: Geolocator.openAppSettings,
              child: Text(l.openAppSettings),
            ),
          if (issue == MapLocationIssue.disabled)
            TextButton(
              onPressed: Geolocator.openLocationSettings,
              child: Text(l.openAppSettings),
            ),
        ],
      ),
    );
  }
}
