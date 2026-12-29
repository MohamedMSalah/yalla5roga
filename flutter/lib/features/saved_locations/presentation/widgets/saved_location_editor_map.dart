import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_map.dart';

class SavedLocationEditorMap extends StatefulWidget {
  const SavedLocationEditorMap({
    super.key,
    required this.controller,
    required this.initialCenter,
    required this.point,
    required this.icon,
    required this.onSelected,
    required this.onGps,
    required this.onMapMoved,
    this.enabled = true,
  });

  final YallaMapController controller;
  final LatLng initialCenter;
  final LatLng? point;
  final IconData icon;
  final bool enabled;
  final ValueChanged<LatLng> onSelected;
  final VoidCallback? onGps;
  final VoidCallback onMapMoved;

  @override
  State<SavedLocationEditorMap> createState() => _SavedLocationEditorMapState();
}

class _SavedLocationEditorMapState extends State<SavedLocationEditorMap> {
  Offset? _marker;
  Offset? _drag;
  int _revision = 0;

  @override
  void didUpdateWidget(covariant SavedLocationEditorMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.point != widget.point) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_project());
      });
    }
  }

  Future<void> _project() async {
    final point = widget.point;
    final map = widget.controller.camera.native;
    final revision = ++_revision;
    if (point == null || map == null || !widget.controller.ready) return;
    try {
      final projected = await map.toScreenLocation(
        ml.LatLng(point.latitude, point.longitude),
      );
      if (!mounted ||
          revision != _revision ||
          map != widget.controller.camera.native)
        return;
      final marker = Offset(projected.x.toDouble(), projected.y.toDouble());
      if (_marker != marker) setState(() => _marker = marker);
    } on Object {
      // The shared map still renders the selected point during style changes.
    }
  }

  Future<void> _drop() async {
    final offset = _drag;
    final map = widget.controller.camera.native;
    final revision = ++_revision;
    setState(() => _drag = null);
    if (offset == null || map == null || !widget.enabled) return;
    try {
      final point = await map.toLatLng(math.Point(offset.dx, offset.dy));
      if (!mounted ||
          revision != _revision ||
          map != widget.controller.camera.native ||
          !widget.enabled)
        return;
      widget.onSelected(LatLng(point.latitude, point.longitude));
    } on Object {
      // Keep the previous confirmed point if the drop cannot be projected.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final point = widget.point;
    final dragTarget = _drag ?? _marker;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            AppMap(
              controller: widget.controller,
              config: MapConfig.locationPicker(
                layout: MapLayout.fullScreen(
                  borderRadius: BorderRadius.circular(18),
                ),
                interactive: widget.enabled,
                personalLocations: true,
                locationButton: false,
                initialCenter: widget.initialCenter,
                initialZoom: point == null ? 12 : 16,
              ),
              attributionTop: 8,
              personalLocations: [
                if (point != null)
                  (
                    key: 'saved-location-editor',
                    point: point,
                    icon: widget.icon,
                    isDefault: true,
                    catalogPlaceId: null,
                  ),
              ],
              onTap: widget.enabled ? widget.onSelected : null,
              onReferencePoint: widget.enabled ? widget.onSelected : null,
              onUserMove: () {
                widget.onMapMoved();
                _revision++;
                if (_marker != null) setState(() => _marker = null);
              },
              onSelectionSettled: (_) => unawaited(_project()),
            ),
            if (dragTarget != null &&
                widget.enabled &&
                (Offset.zero & constraints.biggest).contains(dragTarget))
              Positioned(
                left: dragTarget.dx - 24,
                top: dragTarget.dy - 24,
                width: 48,
                height: 48,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) => setState(() => _drag = dragTarget),
                  onPanUpdate: (details) {
                    if (_drag case final drag?) {
                      setState(() => _drag = drag + details.delta);
                    }
                  },
                  onPanCancel: () => setState(() => _drag = null),
                  onPanEnd: (_) => unawaited(_drop()),
                  child: _drag == null
                      ? const SizedBox.expand()
                      : Icon(
                          Icons.place_rounded,
                          size: 38,
                          color: context.palette.brandStrong,
                        ),
                ),
              ),
            PositionedDirectional(
              start: 8,
              bottom: 8,
              child: IconButton.filledTonal(
                tooltip: l.savedLocationUseGps,
                onPressed: widget.onGps,
                icon: const Icon(Icons.my_location_rounded),
                style: IconButton.styleFrom(minimumSize: const Size.square(48)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
