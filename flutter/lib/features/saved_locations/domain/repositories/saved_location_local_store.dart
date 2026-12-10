import '../entities/default_starting_location.dart';
import '../entities/saved_location.dart';

typedef SavedLocationSnapshot = ({
  List<SavedLocation> locations,
  DefaultStartingLocation? defaultLocation,
});

typedef PendingLocationChange = ({String? id, SavedLocationDraft draft});

abstract interface class SavedLocationLocalStore {
  Future<SavedLocationSnapshot?> read(String owner);
  Future<bool> write(String owner, SavedLocationSnapshot? view);
  Future<List<PendingLocationChange>> pending(String owner);
  Future<bool> writePending(String owner, List<PendingLocationChange> changes);
}
