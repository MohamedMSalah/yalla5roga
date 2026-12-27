import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/failures.dart';

import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import '../../domain/repositories/saved_location_local_store.dart';
import '../../domain/usecases/saved_location_usecases.dart';

class SavedLocationsProvider extends ChangeNotifier {
  SavedLocationsProvider(this._locations, this._account, {this.localStore});

  final SavedLocationUseCases _locations;
  final SavedLocationLocalStore? localStore;
  String? _account;
  int _session = 0;
  int _readRevision = 0;
  int get session => _session;
  bool get hasAccount => _account != null;
  Future<void>? _read;
  Future<void>? _recovery;
  bool _refreshAfterWrite = false;
  Future<void>? _snapshotRestore;
  List<PendingLocationChange> _pending = const [];

  List<PendingLocationChange> get pending => List.unmodifiable(_pending);
  bool hasPendingEdit(String id) => _pending.any((change) => change.id == id);

  static List<SavedLocation> orderForDisplay(
    List<SavedLocation> locations,
    String? defaultId,
  ) {
    return [...locations]..sort((first, second) {
      if (first.id == defaultId) return first.id == second.id ? 0 : -1;
      if (second.id == defaultId) return 1;
      final date = second.createdAt.compareTo(first.createdAt);
      return date == 0 ? first.id.compareTo(second.id) : date;
    });
  }

  List<SavedLocation> locations = const [];
  DefaultStartingLocation? defaultLocation;
  String? _startingLocationId;

  /// An explicit personal point for this session, falling back to the default.
  DefaultStartingLocation? get startingLocation {
    final selected = locations
        .where((location) => location.id == _startingLocationId)
        .firstOrNull;
    return selected == null
        ? defaultLocation
        : DefaultStartingLocation.personal(selected);
  }

  bool useAsStartingLocation(StartingLocationSource source, String id) {
    if (!hasAccount) return false;
    if (source == StartingLocationSource.savedLocation) {
      if (!locations.any((location) => location.id == id)) return false;
      _startingLocationId = id;
    } else {
      if (!(defaultLocation?.matches(source, id) ?? false)) return false;
      _startingLocationId = null;
    }
    notifyListeners();
    return true;
  }

  bool isLoading = false;
  bool hasLoaded = false;
  bool hasRemoteSnapshot = false;
  bool isSaving = false;
  bool get isBusy => isSaving || _recovery != null;
  Failure? readFailure;
  Failure? writeFailure;

  static bool isValidLocation(SavedLocation location) =>
      location.latitude.isFinite &&
      location.longitude.isFinite &&
      location.latitude.abs() <= 90 &&
      location.longitude.abs() <= 180;

  static bool isValidDefaultLocation(DefaultStartingLocation? selected) =>
      selected != null &&
      selected.source == StartingLocationSource.savedLocation &&
      selected.latitude.isFinite &&
      selected.longitude.isFinite &&
      selected.latitude.abs() <= 90 &&
      selected.longitude.abs() <= 180;

  bool get hasValidSavedLocation {
    final selected = defaultLocation;
    return selected != null &&
        isValidDefaultLocation(selected) &&
        locations.any(
          (row) =>
              row.id == selected.referenceId &&
              row.latitude == selected.latitude &&
              row.longitude == selected.longitude &&
              isValidLocation(row),
        );
  }

  bool get requiresMandatorySetup =>
      hasRemoteSnapshot && readFailure == null && !hasValidSavedLocation;

  void bindAccount(String? account) {
    if (_account == account) return;
    _account = account;
    _session++;
    _cancelRead();
    _refreshAfterWrite = false;
    _recovery = null;
    _snapshotRestore = null;
    _pending = const [];
    locations = const [];
    defaultLocation = null;
    _startingLocationId = null;
    hasLoaded = false;
    hasRemoteSnapshot = false;
    isSaving = false;
    readFailure = null;
    writeFailure = null;
    notifyListeners();
  }

  bool matchesSession(int session) => _session == session && hasAccount;

  @override
  void dispose() {
    _session++;
    _cancelRead();
    super.dispose();
  }

  void _cancelRead() {
    _readRevision++;
    _read = null;
    isLoading = false;
  }

  Future<void> refresh() {
    if (!hasAccount) return Future.value();
    if (isSaving) {
      _refreshAfterWrite = true;
      return Future.value();
    }
    final revision = _readRevision;
    return _read ??= _load(revision).whenComplete(() {
      if (_readRevision == revision) _read = null;
    });
  }

  Future<void> _restoreSnapshot() {
    final owner = _account;
    final store = localStore;
    if (owner == null || store == null) return Future.value();
    return _snapshotRestore ??= _loadSnapshot(owner, _session, store);
  }

  Future<void> _loadSnapshot(
    String owner,
    int session,
    SavedLocationLocalStore store,
  ) async {
    final view = store.read(owner);
    final queued = await store.pending(owner);
    final cached = await view;
    if (!matchesSession(session)) return;
    if (cached != null) {
      _applyView(cached.locations, cached.defaultLocation);
      hasLoaded = true;
    }
    _pending = queued;
    notifyListeners();
  }

  void _cacheView() {
    final store = localStore;
    final owner = _account;
    if (store == null || owner == null || !hasLoaded) return;
    unawaited(
      store.write(owner, (
        locations: locations,
        defaultLocation: defaultLocation,
      )),
    );
  }

  Future<void> _load(int revision) async {
    isLoading = true;
    notifyListeners();
    await _restoreSnapshot();
    if (revision != _readRevision) return;
    final result = await _locations.load();
    if (revision != _readRevision) return;
    isLoading = false;
    final failure = result.fold<Failure?>((failure) => failure, (_) => null);
    readFailure = failure;
    if (result.fold<SavedLocationSnapshot?>((_) => null, (value) => value)
        case final value?) {
      _applyView(value.locations, value.defaultLocation);
      if (!locations.any((location) => location.id == _startingLocationId)) {
        _startingLocationId = null;
      }
      hasLoaded = true;
      hasRemoteSnapshot = true;
      _cacheView();
    } else if (failure is AuthFailure || failure?.statusCode == 403) {
      locations = const [];
      defaultLocation = null;
      _startingLocationId = null;
      hasLoaded = false;
      hasRemoteSnapshot = false;
      final store = localStore;
      final owner = _account;
      if (store != null && owner != null) unawaited(store.write(owner, null));
    }
    notifyListeners();
  }

  Future<bool> _write<T>(
    Future<Either<Failure, T>> Function() request,
    void Function(T) apply, {
    bool replaying = false,
  }) async {
    if (!hasAccount || isSaving || (_recovery != null && !replaying)) {
      return false;
    }
    final session = _session;
    _cancelRead();
    isSaving = true;
    writeFailure = null;
    notifyListeners();
    await _restoreSnapshot();
    if (!matchesSession(session)) return false;
    final result = await request();
    if (!matchesSession(session)) return false;
    result.fold((failure) => writeFailure = failure, apply);
    if (result.isRight()) _cacheView();
    isSaving = false;
    final refresh =
        _refreshAfterWrite ||
        (result.isRight() && !hasLoaded) ||
        writeFailure?.statusCode == 404 ||
        writeFailure?.statusCode == 409;
    _refreshAfterWrite = false;
    notifyListeners();
    if (refresh && !replaying) unawaited(this.refresh());
    return result.isRight();
  }

  Future<Either<Failure, SavedLocation>> get(String id) => _locations.get(id);

  Future<bool> save(
    SavedLocationDraft draft, {
    String? id,
    bool queueOffline = true,
  }) async {
    final owner = _account;
    final session = _session;
    if (owner == null || _recovery != null) return false;
    final change = (id: id, draft: draft);
    var queued = false;
    var alreadyPending = false;
    final accepted = await _write<SavedLocation?>(
      () async {
        if (!draft.isValid) return const Left(ValidationFailure());
        if (draft.firstLocationOnly) {
          if (id != null || draft.clientId == null) {
            return const Left(ValidationFailure());
          }
          final result = await _locations
              .save(draft)
              .timeout(
                const Duration(seconds: 20),
                onTimeout: () => const Left(NetworkFailure()),
              );
          return result.fold(Left.new, (saved) {
            if (!saved.isDefault ||
                saved.id != draft.clientId ||
                !isValidLocation(saved)) {
              _refreshAfterWrite = true;
              return const Left(ParseFailure());
            }
            return Right(saved);
          });
        }
        alreadyPending = _pending.isNotEmpty;
        if (!alreadyPending) {
          final result = await _locations.save(draft, id: id);
          if (result.fold(
            (failure) => failure is! NetworkFailure,
            (_) => true,
          )) {
            return result;
          }
        }
        if (!matchesSession(session)) return const Left(AuthFailure());
        if (!queueOffline ||
            localStore == null ||
            (id == null && draft.clientId == null)) {
          return const Left(NetworkFailure());
        }
        if (id != null) {
          final existing = locations
              .where((location) => location.id == id)
              .firstOrNull;
          if (existing == null ||
              draft.clientEditId == null ||
              draft.baseUpdatedAt == null ||
              draft.privacyMode != existing.privacyMode ||
              !mapEquals(
                {
                  for (final entry in draft.groupPermissions)
                    entry.groupId: entry.privacyMode,
                },
                {
                  for (final entry in existing.groupPermissions)
                    entry.groupId: entry.privacyMode,
                },
              )) {
            return const Left(NetworkFailure());
          }
        } else if (draft.privacyMode == SavedLocationPrivacy.authorizedExact ||
            draft.groupPermissions.isNotEmpty) {
          return const Left(NetworkFailure());
        }
        if (_pending.length >= 25 || (id != null && hasPendingEdit(id))) {
          return const Left(CacheFailure());
        }
        queued = await _replacePending(owner, session, [..._pending, change]);
        return queued ? const Right(null) : const Left(CacheFailure());
      },
      (saved) {
        if (saved != null) _applySaved(saved);
      },
    );
    if (queued && alreadyPending && matchesSession(session)) {
      unawaited(recover());
    }
    return accepted;
  }

  Future<bool> _replacePending(
    String owner,
    int session,
    List<PendingLocationChange> changes,
  ) async {
    final stored = await localStore?.writePending(owner, changes) ?? false;
    if (!stored || !matchesSession(session)) return false;
    _pending = changes;
    return true;
  }

  Future<void> recover({bool revalidate = false}) async {
    final owner = _account;
    if (owner == null || isSaving) return;
    final session = _session;
    final wasLoaded = hasLoaded;
    await _restoreSnapshot();
    if (!matchesSession(session) || isSaving) return;
    if (_pending.isEmpty) {
      return revalidate || wasLoaded || readFailure is NetworkFailure
          ? refresh()
          : Future.value();
    }
    return _recovery ??= _replay(owner, session).whenComplete(() {
      if (matchesSession(session)) {
        _recovery = null;
        notifyListeners();
      }
    });
  }

  Future<void> invalidateLoaded() {
    if (!hasAccount) return Future.value();
    if (isSaving || _recovery != null) {
      _refreshAfterWrite = true;
      return Future.value();
    }
    _cancelRead();
    return recover(revalidate: true);
  }

  Future<void> _replay(String owner, int session) async {
    while (matchesSession(session) && _pending.isNotEmpty) {
      final change = _pending.first;
      final committed = await _write(
        () => _locations.save(change.draft, id: change.id),
        _applySaved,
        replaying: true,
      );
      if (!matchesSession(session)) return;
      if (!committed) {
        if (writeFailure is NetworkFailure) readFailure = writeFailure;
        break;
      }
      if (!await _replacePending(owner, session, _pending.skip(1).toList())) {
        if (matchesSession(session)) writeFailure = const CacheFailure();
        break;
      }
    }
    if (!matchesSession(session)) return;
    notifyListeners();
    if (writeFailure is! NetworkFailure) await refresh();
  }

  Future<void> discard(PendingLocationChange change) async {
    final owner = _account;
    if (owner == null || _recovery != null || isSaving) return;
    final remaining = _pending.where((entry) => entry != change).toList();
    await _write(() async {
      final stored = await _replacePending(owner, _session, remaining);
      return stored ? const Right(unit) : const Left(CacheFailure());
    }, (_) {});
  }

  void _applySaved(SavedLocation saved) {
    final exists = locations.any((location) => location.id == saved.id);
    final updated = exists
        ? locations.map(
            (location) => location.id == saved.id ? saved : location,
          )
        : [saved, ...locations];
    if (saved.isDefault) {
      defaultLocation = DefaultStartingLocation.personal(saved);
    } else if (defaultLocation?.matches(
          StartingLocationSource.savedLocation,
          saved.id,
        ) ??
        false) {
      defaultLocation = null;
      _refreshAfterWrite = true;
    }
    _applyView(updated, defaultLocation);
    hasLoaded = true;
    hasRemoteSnapshot = true;
    readFailure = null;
  }

  void _applyView(
    Iterable<SavedLocation> rows,
    DefaultStartingLocation? selected,
  ) {
    defaultLocation = selected?.source == StartingLocationSource.savedLocation
        ? selected
        : null;
    locations = List.unmodifiable(
      rows.map(
        (location) => location.withDefault(
          selected?.matches(
                StartingLocationSource.savedLocation,
                location.id,
              ) ??
              false,
        ),
      ),
    );
  }

  Future<bool> delete(String id) => _write(() => _locations.delete(id), (
    selected,
  ) {
    final remaining = locations.where((location) => location.id != id).toList();
    _applyView(remaining, selected);
    if (_startingLocationId == id) _startingLocationId = null;
    hasLoaded = true;
    hasRemoteSnapshot = true;
    readFailure = null;
    if (selected != null &&
        !remaining.any((l) => l.id == selected.referenceId)) {
      _refreshAfterWrite = true;
    }
  });

  Future<bool> setDefault(StartingLocationSource source, String id) {
    if (source != StartingLocationSource.savedLocation) {
      return Future.value(false);
    }
    return _write(
      () => _locations.setDefault(source, id),
      (selected) => _applyView(locations, selected),
    );
  }

  Future<bool> updateDefaultBookmarkTransportation(
    TransportationMode? mode,
  ) async {
    final selected = defaultLocation;
    if (selected == null ||
        selected.source != StartingLocationSource.savedPlace ||
        selected.preferredTransportationMode == mode) {
      return false;
    }
    return _write(
      () => _locations.updateBookmarkTransportation(selected.referenceId, mode),
      (savedMode) {
        final current = defaultLocation;
        if (current != null &&
            current.matches(selected.source, selected.referenceId)) {
          defaultLocation = current.withTransportation(savedMode);
        }
      },
    );
  }

  Future<bool> clearDefault() async {
    if (locations.isNotEmpty) return false;
    return _write(_locations.clearDefault, (_) => defaultLocation = null);
  }

  void savedPlaceRemoved(String id) {
    if (!hasAccount || (!hasLoaded && !isLoading && !isSaving)) return;
    if (defaultLocation?.matches(StartingLocationSource.savedPlace, id) ??
        false) {
      defaultLocation = null;
    }
    if (isSaving) {
      _refreshAfterWrite = true;
      notifyListeners();
      return;
    }
    _cancelRead();
    unawaited(refresh());
  }
}
