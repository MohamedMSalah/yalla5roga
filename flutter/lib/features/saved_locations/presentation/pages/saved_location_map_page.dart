import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/maps/yalla_map_style.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';

import '../providers/saved_locations_provider.dart';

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
                        YallaMapView(
                          controller: _controller,
                          center: widget.initial ?? cairoMapCenter,
                          zoom: widget.initial == null ? 12 : 16,
                          onUserMove: () => setState(() => _moving = true),
                          onSelectionSettled: (point) {
                            if (_settledPoint == point && !_moving) return;
                            setState(() {
                              _settledPoint = point;
                              _moving = false;
                            });
                          },
                          onTap: (point) {
                            setState(() => _moving = true);
                            _controller.focus(
                              point,
                              zoom: _controller.camera.position?.zoom ?? 16,
                            );
                          },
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
                  Padding(
                    padding: Responsive.pagePadding(),
                    child: ListenableBuilder(
                      listenable: _controller,
                      builder: (context, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _controller.failed
                                ? l.mapBasemapUnavailable
                                : l.savedLocationMapHint,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          CustomButton(
                            label: l.selectMapLocation,
                            onPressed:
                                _settledPoint == null ||
                                    _moving ||
                                    !_controller.ready
                                ? null
                                : _confirm,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : AppEmptyState(message: l.dataLoadFailed),
      ),
    );
  }
}
