import 'package:yalla_5roga/core/cache/offline_snapshots.dart';

import '../../domain/repositories/saved_location_local_store.dart';
import '../models/default_starting_location_model.dart';
import '../models/saved_location_model.dart';

class SavedLocationSnapshotStore implements SavedLocationLocalStore {
  const SavedLocationSnapshotStore(this._snapshots);

  final OfflineSnapshots _snapshots;

  @override
  SavedLocationSnapshot? read(String owner) {
    final view = _snapshots.readPersonalLocations(owner);
    if (view == null) return null;
    try {
      return (
        locations: List.unmodifiable(
          (view['locations'] as List).cast<Map<String, dynamic>>().map(
            SavedLocationModel.fromJson,
          ),
        ),
        defaultLocation: switch (view['default']) {
          final Map<String, dynamic> selected =>
            DefaultStartingLocationModel.fromJson(selected),
          _ => null,
        },
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> write(String owner, SavedLocationSnapshot? view) =>
      _snapshots.writePersonalLocations(
        owner,
        view == null
            ? null
            : {
                'locations': view.locations
                    .map(SavedLocationModel.snapshot)
                    .toList(),
                'default': view.defaultLocation == null
                    ? null
                    : DefaultStartingLocationModel.snapshot(
                        view.defaultLocation!,
                      ),
              },
      );

  @override
  List<PendingLocationChange> pending(String owner) {
    final saved = _snapshots.readPersonalLocations(owner, pending: true);
    final rows = saved?['changes'];
    if (rows is! List) return const [];
    final changes = <PendingLocationChange>[];
    for (final row in rows.whereType<Map<String, dynamic>>()) {
      try {
        final id = row['id'] as String?;
        final draft = SavedLocationModel.draftFromJson(row);
        if (draft.isValid && (id != null || draft.clientId != null)) {
          changes.add((id: id, draft: draft));
        }
      } on Object {
        // A malformed entry does not hide other pending saves.
      }
    }
    return changes;
  }

  @override
  Future<bool> writePending(
    String owner,
    List<PendingLocationChange> changes,
  ) => _snapshots.writePersonalLocations(
    owner,
    changes.isEmpty
        ? null
        : {
            'changes': [
              for (final change in changes)
                {...SavedLocationModel.toJson(change.draft), 'id': change.id},
            ],
          },
    pending: true,
  );
}
