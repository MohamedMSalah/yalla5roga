import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geolocator/geolocator.dart';

class AccessProvider extends ChangeNotifier {
  static const managed = [
    Permission.locationWhenInUse,
    Permission.contacts,
    Permission.notification,
  ];
  Map<Permission, PermissionStatus?> states = {};
  bool? locationEnabled;
  int _epoch = 0;
  bool busy = false;

  Future<void> refresh() async {
    final epoch = ++_epoch;
    final statuses = <Permission, PermissionStatus?>{};
    for (final permission in managed) {
      try {
        statuses[permission] = await permission.status;
      } catch (_) {
        statuses[permission] = null;
      }
    }
    bool? enabled;
    try {
      enabled = await Geolocator.isLocationServiceEnabled();
    } catch (_) {}
    if (epoch != _epoch) return;
    states = statuses;
    locationEnabled = enabled;
    notifyListeners();
  }

  Future<bool> manage(Permission permission) async {
    if (busy) return false;
    busy = true;
    notifyListeners();
    final epoch = _epoch;
    try {
      if (states[permission] == PermissionStatus.denied) {
        final status = await permission.request();
        if (status.isPermanentlyDenied) await openAppSettings();
        return status.isGranted;
      }
      await openAppSettings();
      return false;
    } finally {
      busy = false;
      if (epoch == _epoch) await refresh();
    }
  }

  @override
  void dispose() {
    _epoch++;
    super.dispose();
  }
}
