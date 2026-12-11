import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';

class RouteUnavailableWidget extends StatelessWidget {
  const RouteUnavailableWidget({super.key, required this.status});

  final RoutePreviewStatus status;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Semantics(
      liveRegion: true,
      child: Text(switch (status) {
        RoutePreviewStatus.unsupportedMode => l.routePreviewUnsupported,
        RoutePreviewStatus.startingLocationRequired =>
          l.startingLocationSetupRequired,
        RoutePreviewStatus.transportationRequired => l.routePreviewChooseMode,
        RoutePreviewStatus.routingConsentRequired =>
          l.routePreviewRoutingConsentRequired,
        RoutePreviewStatus.noRoute => l.routePreviewNoRoute,
        _ => l.routePreviewUnavailable,
      }),
    );
  }
}
