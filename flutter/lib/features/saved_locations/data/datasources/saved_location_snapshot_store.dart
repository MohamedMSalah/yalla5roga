import 'package:yalla_5roga/core/cache/offline_snapshots.dart';
import 'package:yalla_5roga/core/cache/personal_location_cache.dart';

import '../../domain/entities/saved_location.dart';
import '../../domain/repositories/saved_location_local_store.dart';
import '../models/default_starting_location_model.dart';
import '../models/saved_location_model.dart';

class SavedLocationSnapshotStore implements SavedLocationLocalStore {
  const SavedLocationSnapshotStore(this._snapshots, [this._cache]);

  final OfflineSnapshots _snapshots;
  final PersonalLocationCache? _cache;

  String _key(bool pending) => pending ? 'saved-pending' : 'saved-view';

  Future<Map<String, dynamic>?> _read(
    String owner, {
    bool pending = false,
  }) async {
    final existing = await _cache?.read(owner, _key(pending));
    if (existing != null) return existing;
    final legacy = _snapshots.readPersonalLocations(owner, pending: pending);
    if (legacy != null &&
        (await _cache?.write(owner, _key(pending), legacy) ?? false)) {
      await _snapshots.writePersonalLocations(owner, null, pending: pending);
    }
    return legacy;
  }

  Future<bool> _write(
    String owner,
    Map<String, dynamic>? value, {
    bool pending = false,
  }) =>
      _cache?.write(owner, _key(pending), value) ??
      _snapshots.writePersonalLocations(owner, value, pending: pending);

  @override
  Future<SavedLocationSnapshot?> read(String owner) async {
    final view = await _read(owner);
    if (view == null) return null;
    try {
      return (
        locations: List<SavedLocation>.unmodifiable(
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
  Future<bool> write(String owner, SavedLocationSnapshot? view) => _write(
    owner,
    view == null
        ? null
        : {
            'locations': view.locations
                .map(SavedLocationModel.snapshot)
                .toList(),
            'default': view.defaultLocation == null
                ? null
                : DefaultStartingLocationModel.snapshot(view.defaultLocation!),
          },
  );

  @override
  Future<List<PendingLocationChange>> pending(String owner) async {
    final saved = await _read(owner, pending: true);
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
  ) => _write(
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
