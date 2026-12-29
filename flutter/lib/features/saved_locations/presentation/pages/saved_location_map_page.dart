import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/maps/yalla_map_style.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_map.dart';

import '../providers/saved_locations_provider.dart';

import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_map_confirmation.dart';

class SavedLocationMapPage extends StatefulWidget {
  const SavedLocationMapPage({super.key, this.initial, required this.session});

  final LatLng? initial;
  final int session;

  @override
  State<SavedLocationMapPage> createState() => _SavedLocationMapPageState();
}

class _SavedLocationMapPageState extends State<SavedLocationMapPage> {
  final _controller = YallaMapController();
  LatLng? _settledPoint;
  bool _moving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _focusPoint(LatLng point) {
    setState(() => _moving = true);
    _controller.focus(point, zoom: _controller.camera.position?.zoom ?? 16);
  }

  void _confirm() {
    if (_moving || !_controller.ready) return;
    final point = _settledPoint;
    if (point == null) return;
    final longitude = (point.longitude + 180) % 360 - 180;
    Navigator.of(context).pop(LatLng(point.latitude, longitude));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final active = context.watch<SavedLocationsProvider>().matchesSession(
      widget.session,
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.startingPickOnMap)),
      body: SafeArea(
        child: active
            ? Column(
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AppMap(
                          controller: _controller,
                          config: MapConfig.locationPicker(
                            locationButton: true,
                            initialCenter: widget.initial ?? cairoMapCenter,
                            initialZoom: widget.initial == null ? 12 : 16,
                          ),
                          onUserMove: () => setState(() => _moving = true),
                          onSelectionSettled: (point) {
                            if (_settledPoint == point && !_moving) return;
                            setState(() {
                              _settledPoint = point;
                              _moving = false;
                            });
                          },
                          onTap: _focusPoint,
                          onLocationFound: _focusPoint,
                        ),

                        IgnorePointer(
                          child: Center(
                            child: FractionalTranslation(
                              translation: const Offset(0, -0.43),
                              child: Icon(
                                Icons.location_on_rounded,
                                size: 52 * YallaMapStyle.pinScale,
                                color: context.palette.brandStrong,
                                shadows: const [
                                  Shadow(color: Colors.black54, blurRadius: 8),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SavedLocationMapConfirmation(
                    controller: _controller,
                    pointSelected: _settledPoint != null && !_moving,
                    onConfirm: _confirm,
                  ),
                ],
              )
            : AppEmptyState(message: l.dataLoadFailed),
      ),
    );
  }
}
