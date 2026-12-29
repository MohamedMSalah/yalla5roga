import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';

/// Alias matching the unified [AppMap] naming convention.
typedef AppMapController = YallaMapController;

/// Route-owned camera state survives style changes and map-page navigation.
///
/// An optional owner token guards [attach] and [detach] so fast route
/// transitions or multiple [AppMap] instances never detach a newer mount.
class YallaMapController extends ChangeNotifier {
  final camera = YallaMapCameraManager();
  final attributionInset = ValueNotifier<double>(0);
  final cameraPosition = ValueNotifier<ml.CameraPosition?>(null);
  VoidCallback? _pending;
  Object? _owner;
  bool ready = false;
  bool failed = false;
  bool disposed = false;
  double selectionBottom = 0;
  double selectionTop = 0;
  LatLng selectionPoint = cairoMapCenter;

  bool get loading => !ready && !failed;

  void attach([Object? owner]) {
    if (disposed) return;
    _owner = owner;
    ready = true;
    final action = _pending;
    _pending = null;
    action?.call();
    notifyListeners();
  }

  void detach([Object? owner]) {
    if (owner != null && _owner != null && !identical(owner, _owner)) {
      return;
    }
    final changed = ready || camera.native != null;
    _owner = null;
    ready = false;
    camera.native = null;
    if (changed && !disposed) notifyListeners();
  }

  void updateCameraPosition(ml.CameraPosition position) {
    if (disposed) return;
    camera.position = position;
    cameraPosition.value = position;
  }

  void clearPendingCamera() => _pending = null;

  void _whenReady(VoidCallback action) {
    if (disposed) return;
    if (ready) {
      action();
    } else {
      _pending = action;
    }
  }

  void _run(Future<void> Function() action) => _whenReady(
    () => unawaited(action().catchError((Object _) => reportFailure(true))),
  );

  void focus(LatLng point, {double zoom = 16}) =>
      _run(() => camera.focus(point, zoom: zoom));

  void zoomBy(double delta) {
    // Never replace a queued search/GPS focus while the style is loading.
    if (ready) _run(() => camera.zoomBy(delta));
  }

  void resetOrientation() => _run(camera.resetOrientation);

  void focusSelection(LatLng point, {double zoom = 16}) => _run(
    () => camera.focus(
      point,
      zoom: zoom,
      bottom: selectionBottom,
      top: selectionTop,
    ),
  );

  void fit(List<LatLng> points, {required EdgeInsets padding}) =>
      _run(() => camera.fit(points, padding));

  void reportFailure(bool value) {
    if (disposed || value == failed) return;
    failed = value;
    notifyListeners();
  }

  @override
  void dispose() {
    disposed = true;
    _pending = null;
    detach();
    attributionInset.dispose();
    cameraPosition.dispose();
    super.dispose();
  }
}
