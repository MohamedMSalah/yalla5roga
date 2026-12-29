import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/saved_location.dart';
import '../widgets/location_source_selector.dart';
import 'first_location_page.dart';

/// Unified saved-location entry point reusing [FirstLocationPage] and its widgets
/// for both adding and editing saved locations.
class AddEditLocationPage extends StatelessWidget {
  const AddEditLocationPage({
    super.key,
    this.existing,
    this.makeDefault = false,
    this.initialMethod,
    this.initialPoint,
    this.initialType,
    this.expectedSession,
  });

  final SavedLocation? existing;
  final bool makeDefault;
  final LocationSelectionMethod? initialMethod;
  final LatLng? initialPoint;
  final SavedLocationType? initialType;
  final int? expectedSession;

  @override
  Widget build(BuildContext context) {
    final location = existing;
    if (location == null) {
      return FirstLocationPage.add(
        initialPoint: initialPoint,
        expectedSession: expectedSession,
        initialType: initialType,
        startGps: initialMethod == LocationSelectionMethod.gps,
        makeDefault: makeDefault,
      );
    }
    return FirstLocationPage.edit(
      existing: location,
      expectedSession: expectedSession,
    );
  }
}
