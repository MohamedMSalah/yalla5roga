
import 'saved_location.dart';

enum StartingLocationSource { savedLocation, savedPlace }

class DefaultStartingLocation {
  const DefaultStartingLocation({
    required this.source,
    required this.referenceId,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.approximateArea,
  });

  DefaultStartingLocation.personal(SavedLocation location)
    : this(
        source: StartingLocationSource.savedLocation,
        referenceId: location.id,
        name: location.name,
        latitude: location.latitude,
        longitude: location.longitude,
        approximateArea: location.approximateArea,
      );

  final StartingLocationSource source;
  final String referenceId;
  final String name;
  final double latitude;
  final double longitude;
  final String? approximateArea;


  bool matches(StartingLocationSource source, String id) =>
      this.source == source && referenceId == id;
}
