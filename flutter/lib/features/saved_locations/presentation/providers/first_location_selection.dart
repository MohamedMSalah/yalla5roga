import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';

import '../../domain/entities/saved_location.dart';
import 'saved_location_address_provider.dart';

/// A camera target is not a selection until a user gesture, search or GPS fix.
class FirstLocationSelection extends ChangeNotifier {
  FirstLocationSelection(
    LocationRepository repository, {
    this.gps = const MapLocation(reuse: Duration.zero, reportTimeout: true),
  }) : _lookup = SavedLocationAddressProvider(repository);

  final MapLocation gps;
  final SavedLocationAddressProvider _lookup;
  String language = 'en';
  int _revision = 0;
  bool _disposed = false;
  LatLng? point;
  LatLng? _touchOrigin;
  String? address, area, placeId;
  MapLocationIssue? issue;
  bool timedOut = false, approximate = false, locating = false, moving = false;
  bool get resolving => _lookup.resolving;
  bool get failed => _lookup.failed;

  void _reset() {
    _revision++;
    _lookup.cancel();
    locating = moving = timedOut = approximate = false;
    issue = null;
    point = null;
    _touchOrigin = null;
    address = area = placeId = null;
  }

  void clear() {
    _reset();
    notifyListeners();
  }

  /// Pre-populates an existing saved location without triggering a reverse-geocode call.
  void seed({
    required LatLng point,
    String? address,
    String? area,
    String? placeId,
  }) {
    _reset();
    this.point = point;
    this.address = address;
    this.area = area;
    this.placeId = placeId;
    notifyListeners();
  }

  void touchStarted(LatLng? cameraCenter) {
    _touchOrigin = cameraCenter;
    if (locating) {
      _revision++;
      locating = false;
      notifyListeners();
    }
  }

  // Native double-tap zoom and short flicks may start moving after pointer-up.
  // Compare camera targets only across a real touch, never on initial layout.
  void cameraSettled(LatLng? center) {
    final origin = _touchOrigin;
    _touchOrigin = null;
    if (origin != null && center != null && center != origin) select(center);
  }

  void beginMovement() {
    _reset();
    moving = true;
    notifyListeners();
  }

  void settle(LatLng target) {
    if (moving) select(target);
  }

  void select(LatLng target, {LocationHit? hit, bool lowAccuracy = false}) {
    if (!target.latitude.isFinite ||
        target.latitude.abs() > 90 ||
        !target.longitude.isFinite) {
      clear();
      return;
    }
    _reset();
    point = target.longitude.abs() <= 180
        ? target
        : LatLng(target.latitude, (target.longitude + 180) % 360 - 180);
    approximate = lowAccuracy;
    if (hit != null) {
      placeId = hit.catalogPlaceId;
      _apply(hit);
    } else {
      _lookup.resolve(
        point!,
        language: language,
        isActive: () => !_disposed,
        onHit: _apply,
        onChanged: notifyListeners,
      );
    }
    notifyListeners();
  }

  void _apply(LocationHit hit) {
    final title = hit.name.trim();
    final district = hit.area.trim();
    final full = hit.address?.trim();
    final description = full != null && full.isNotEmpty
        ? full
        : [
            title,
            if (!title.toLowerCase().contains(district.toLowerCase())) district,
          ].where((value) => value.isNotEmpty).join(', ');
    address = description.isEmpty
        ? null
        : description.characters.take(500).toString();
    area = district.isEmpty ? null : district.characters.take(50).toString();
  }

  Future<LatLng?> locate() async {
    if (locating) return null;
    final revision = ++_revision;
    locating = true;
    issue = null;
    timedOut = false;
    notifyListeners();
    try {
      final fix = await gps
          .locateFix(requestPermission: true)
          .timeout(const Duration(seconds: 20));
      if (_disposed || revision != _revision) return null;
      if (fix.point case final target?) {
        final accuracy = fix.accuracy;
        select(
          target,
          lowAccuracy:
              accuracy == null ||
              !accuracy.isFinite ||
              accuracy <= 0 ||
              accuracy > 100,
        );
        return point;
      }
      issue = fix.issue ?? MapLocationIssue.unavailable;
    } on TimeoutException {
      if (revision == _revision) timedOut = true;
    } finally {
      if (!_disposed && revision == _revision) {
        locating = false;
        notifyListeners();
      }
    }
    return null;
  }

  SavedLocationDraft? draft(
    String name,
    SavedLocationType type,
    String id, {
    bool onboarding = true,
    bool makeDefault = false,
    bool isEditing = false,
    SavedLocationPrivacy? privacyMode,
    List<SavedLocationGroupPermission>? groupPermissions,
    DateTime? baseUpdatedAt,
  }) {
    final selected = point;
    if (selected == null || moving || locating) return null;
    return SavedLocationDraft(
      clientId: isEditing ? null : id,
      clientEditId: isEditing ? id : null,
      baseUpdatedAt: baseUpdatedAt,
      firstLocationOnly: onboarding,
      setAsDefault: makeDefault,
      privacyMode: privacyMode ?? SavedLocationPrivacy.approximate,
      groupPermissions: groupPermissions ?? const [],
      name: name.trim(),
      type: type,
      latitude: selected.latitude,
      longitude: selected.longitude,
      approximateArea: area,
      address: address,
      placeId: placeId,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    _lookup.cancel();
    super.dispose();
  }
}
