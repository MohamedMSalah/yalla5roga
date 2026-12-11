import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';
import 'package:yalla_5roga/core/widgets/transportation_mode_chip.dart';

class RouteInformationCard extends StatelessWidget {
  const RouteInformationCard({
    super.key,
    required this.preview,
    required this.selected,
  });

  final RoutePreviewEntity preview;
  final int selected;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final route = preview.routes.isEmpty ? null : preview.routes[selected];
    String pointName(RoutePreviewPoint value) {
      final name = l.locale.languageCode == 'ar'
          ? value.arabicName ?? value.name
          : value.name;
      return name ??
          l.digits(
            [
              value.point.latitude,
              value.point.longitude,
            ].map((coordinate) => coordinate.toStringAsFixed(5)).join(', '),
          );
    }

    final origin = preview.origin;
    final originLabel = origin == null
        ? switch (preview.startingLocationStatus) {
            EffectiveLocationStatus.consentRequired =>
              l.startingContextConsentRequired,
            EffectiveLocationStatus.excluded => l.startingContextExcluded,
            _ => l.startingLocationSetupRequired,
          }
        : pointName(origin);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            for (final (label, value) in [
              (l.meetupStartingPoint, originLabel),
              (l.routePreviewDestination, pointName(preview.destination)),
              (
                l.transportationTitle,
                TransportationModeChip.label(l, preview.mode),
              ),
              (
                l.routePreviewDistance,
                route == null
                    ? l.routePreviewNoEstimate
                    : l.routePreviewMeters(route.distanceMeters.round()),
              ),
              (
                l.routePreviewDuration,
                route == null
                    ? l.routePreviewNoEstimate
                    : l.routePreviewMinutes(
                        (route.durationSeconds / 60).ceil(),
                      ),
              ),
            ])
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: context.texts.titleSmall),
                  Text(value),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
