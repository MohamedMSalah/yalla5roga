import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/maps/personal_route_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';

class RoutePreviewMap extends StatefulWidget {
  const RoutePreviewMap({
    super.key,
    required this.preview,
    required this.selected,
  });

  final RoutePreviewEntity preview;
  final int selected;

  @override
  State<RoutePreviewMap> createState() => _RoutePreviewMapState();
}

class _RoutePreviewMapState extends State<RoutePreviewMap> {
  final _map = YallaMapController();
  late PersonalRouteOverlay _overlay;

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(covariant RoutePreviewMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preview != widget.preview ||
        oldWidget.selected != widget.selected) {
      _update();
    }
  }

  void _update() {
    final preview = widget.preview;
    final routes = preview.routes;
    final selected = routes.isEmpty ? null : routes[widget.selected];
    _overlay = (
      selected: selected?.points ?? const [],
      alternatives: [
        if (preview.capabilities?.supportsAlternatives == true)
          for (final route in routes)
            if (route != selected) route.points,
      ],
      origin: preview.origin?.point,
      destination: preview.destination.point,
    );
    final points = {
      _overlay.destination,
      ?_overlay.origin,
      ..._overlay.selected,
    }.toList();
    if (points.length == 1) {
      _map.focus(points.single, zoom: 14);
    } else {
      _map.fit(points, padding: const EdgeInsets.all(36));
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Responsive.radiusMd),
    child: YallaMapView(
      controller: _map,
      center: _overlay.destination,
      personalRoute: _overlay,
    ),
  );
}
