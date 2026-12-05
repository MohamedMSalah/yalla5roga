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
  bool _restoredSnapshot = false;
  List<PendingLocationChange> _pending = const [];

  List<PendingLocationChange> get pending => List.unmodifiable(_pending);
  bool hasPendingEdit(String id) => _pending.any((change) => change.id == id);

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
  bool isSaving = false;
  bool get isBusy => isSaving || _recovery != null;
  Failure? readFailure;
  Failure? writeFailure;

  void bindAccount(String? account) {
    if (_account == account) return;
    _account = account;
    _session++;
    _cancelRead();
    _refreshAfterWrite = false;
    _recovery = null;
    _restoredSnapshot = false;
    _pending = const [];
    locations = const [];
    defaultLocation = null;
    _startingLocationId = null;
    hasLoaded = false;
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
    if (!hasAccount || isSaving) return Future.value();
    _restoreSnapshot();
    final revision = _readRevision;
    return _read ??= _load(revision).whenComplete(() {
      if (_readRevision == revision) _read = null;
    });
  }

  void _restoreSnapshot() {
    final owner = _account;
    if (owner == null || _restoredSnapshot) return;
    _restoredSnapshot = true;
    final cached = localStore?.read(owner);
    if (cached != null) {
      locations = cached.locations;
      defaultLocation = cached.defaultLocation;
      hasLoaded = true;
    }
    _pending = localStore?.pending(owner) ?? const [];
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
    final locationsRequest = _locations.list();
    final defaultRequest = _locations.getDefault();
    final list = await locationsRequest;
    final selection = await defaultRequest;
    if (revision != _readRevision) return;
    isLoading = false;
    final failure =
        list.fold<Failure?>((failure) => failure, (_) => null) ??
        selection.fold<Failure?>((failure) => failure, (_) => null);
    readFailure = failure;
    if (failure == null) {
      locations = list.getOrElse(() => const []);
      defaultLocation = selection.getOrElse(() => null);
      if (!locations.any((location) => location.id == _startingLocationId)) {
        _startingLocationId = null;
      }
      hasLoaded = true;
      _cacheView();
    } else if (failure is AuthFailure || failure.statusCode == 403) {
      locations = const [];
      defaultLocation = null;
      _startingLocationId = null;
      hasLoaded = false;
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
    _restoreSnapshot();
    final session = _session;
    _cancelRead();
    isSaving = true;
    writeFailure = null;
    notifyListeners();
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

  Future<bool> save(SavedLocationDraft draft, {String? id}) async {
    final owner = _account;
    final session = _session;
    if (owner == null || _recovery != null) return false;
    final change = (id: id, draft: draft);
    var queued = false;
    var alreadyPending = false;
    final accepted = await _write<SavedLocation?>(
      () async {
        if (!draft.isValid) return const Left(ValidationFailure());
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
        if (localStore == null || (id == null && draft.clientId == null)) {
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

  Future<void> recover({bool revalidate = false}) {
    final owner = _account;
    if (owner == null || isSaving) return Future.value();
    _restoreSnapshot();
    final session = _session;
    if (_pending.isEmpty) {
      return revalidate || hasLoaded || readFailure is NetworkFailure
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
    locations = List.unmodifiable(
      exists
          ? locations.map(
              (location) => location.id == saved.id ? saved : location,
            )
          : [saved, ...locations],
    );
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
  }

  Future<bool> delete(String id) => _write(() => _locations.delete(id), (_) {
    locations = List.unmodifiable(
      locations.where((location) => location.id != id),
    );
    if (_startingLocationId == id) _startingLocationId = null;
    if (defaultLocation?.matches(StartingLocationSource.savedLocation, id) ??
        false) {
      defaultLocation = null;
    }
  });

  Future<bool> setDefault(StartingLocationSource source, String id) => _write(
    () => _locations.setDefault(source, id),
    (selected) => defaultLocation = selected,
  );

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

  Future<bool> clearDefault() =>
      _write(_locations.clearDefault, (_) => defaultLocation = null);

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
