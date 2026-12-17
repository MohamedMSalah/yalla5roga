import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/app_permissions.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';

class DiscoverLocationMessage extends StatelessWidget {
  const DiscoverLocationMessage({
    super.key,
    required this.issue,
    required this.onLocate,
  });

  final MapLocationIssue? issue;
  final VoidCallback onLocate;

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
    final label = switch (issue) {
      MapLocationIssue.denied => l10n.allowLocation,
      MapLocationIssue.unavailable => l10n.retry,
      _ => l10n.openAppSettings,
    };
    void act() {
      if (issue == MapLocationIssue.disabled ||
          issue == MapLocationIssue.deniedForever) {
        AppPermissions.openSettings(
          l10n,
          services: issue == MapLocationIssue.disabled,
        );
      } else {
        onLocate();
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < 48) return const SizedBox.shrink();
        return Material(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(Responsive.radiusMd),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(liveRegion: true, child: Text(message)),
                  TextButton(onPressed: act, child: Text(label)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
