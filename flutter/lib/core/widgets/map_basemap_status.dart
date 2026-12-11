import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class MapBasemapStatus extends StatelessWidget {
  const MapBasemapStatus({
    super.key,
    required this.controller,
    required this.offline,
    required this.top,
    required this.endInset,
  });

  final YallaMapController controller;
  final bool Function() offline;
  final double top;
  final double endInset;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final isOffline = offline();
      if (!controller.failed && !isOffline) return const SizedBox.shrink();
      return PositionedDirectional(
        top: top,
        start: 12,
        end: 12 + endInset,
        child: Material(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              isOffline
                  ? context.l10n.mapOfflineResources
                  : context.l10n.mapBasemapUnavailable,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    },
  );
}
