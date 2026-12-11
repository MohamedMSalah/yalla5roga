import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/cache/personal_location_cache.dart';
import 'package:yalla_5roga/core/error/failures.dart';

import '../../domain/entities/routing_capabilities.dart';
import '../../domain/entities/transportation_preference.dart';
import '../../domain/repositories/transportation_preferences_repository.dart';

class TransportationPreferencesProvider extends ChangeNotifier {
  TransportationPreferencesProvider(
    this._repository,
    this._account, {
    this.cache,
  });

  final TransportationPreferencesRepository _repository;
  final PersonalLocationCache? cache;
  static const _cacheKey = 'transportation';
  String? _account;
  int _session = 0;
  int get session => _session;
  bool matchesSession(int session) => _account != null && _session == session;

  TransportationPreference? preference;
  List<RoutingCapabilities> capabilities = const [];
  bool get allRoutesUnavailable =>
      capabilities.isNotEmpty &&
      capabilities.every((entry) => !entry.supportsRoutes);
  Failure? readFailure;
  Failure? writeFailure;
  bool isLoading = false;
  bool isSaving = false;
  TransportationPreference? _confirmed;
  TransportationMode? _pending;
  bool get pendingSynchronization => _pending != null;
  bool _opened = false;

  void bindAccount(String? account) {
    if (_account == account) return;
    _account = account;
    _session++;
    _opened = false;
    _confirmed = null;
    _pending = null;
    preference = null;
    capabilities = const [];
    readFailure = null;
    writeFailure = null;
    isLoading = false;
    isSaving = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _session++;
    super.dispose();
  }

  Future<void> refresh() async {
    final session = _session;
    if (!matchesSession(session) || isLoading || isSaving) return;
    isLoading = true;
    _opened = true;
    readFailure = null;
    notifyListeners();

    if (_confirmed == null && cache != null) {
      final cached = await cache!.read(_account!, _cacheKey);
      if (!matchesSession(session)) return;
      if (cached != null) {
        _confirmed = TransportationPreference(
          defaultMode: _mode(cached['confirmed']),
        );
        _pending = _mode(cached['pending']);
        preference = TransportationPreference(
          defaultMode: _pending ?? _confirmed?.defaultMode,
        );
        notifyListeners();
      }
    }
    final capabilityRequest = _repository.getRoutingCapabilities();
    final result = await _repository.getTransportationPreference();
    final support = await capabilityRequest;
    if (!matchesSession(session)) return;

    final incoming = result.fold<TransportationPreference?>((failure) {
      readFailure = failure;
      if (failure is AuthFailure || failure.statusCode == 403) {
        preference = _confirmed = null;
        _pending = null;
      }
      return null;
    }, (value) => value);
    capabilities = support.getOrElse(() => capabilities);
    if (incoming != null) {
      final desired = _pending;
      if (desired != null &&
          incoming.defaultMode != desired &&
          incoming.defaultMode == _confirmed?.defaultMode) {
        await _submit(desired, incoming, session);
      } else {
        if (desired != null && incoming.defaultMode != desired) {
          writeFailure = const ValidationFailure();
        }
        _confirmed = preference = incoming;
        _pending = null;
      }
    }
    if (!matchesSession(session)) return;
    await _persist(_account!);
    if (!matchesSession(session)) return;
    isLoading = false;
    notifyListeners();
  }

  Future<void> refreshLoaded() => _opened ? refresh() : Future.value();

  Future<void> update(TransportationMode? mode) async {
    final session = _session;
    if (!matchesSession(session) ||
        isLoading ||
        isSaving ||
        _confirmed == null ||
        preference?.defaultMode == mode) {
      return;
    }
    isSaving = true;
    writeFailure = null;
    final previous = _confirmed!;
    final desired = mode ?? TransportationMode.car;
    preference = TransportationPreference(defaultMode: desired);
    notifyListeners();
    await _submit(desired, previous, session);
    if (!matchesSession(session)) return;
    isSaving = false;
    notifyListeners();
    if (writeFailure?.statusCode == 409) await refresh();
  }

  Future<void> _submit(
    TransportationMode desired,
    TransportationPreference previous,
    int session,
  ) async {
    final result = await _repository.updateTransportationPreference(
      desired,
      expected: previous,
    );
    if (!matchesSession(session)) return;
    _confirmed = previous;
    result.fold(
      (failure) {
        writeFailure = failure;
        _pending = failure is NetworkFailure && cache != null ? desired : null;
        preference = _pending == null
            ? previous
            : TransportationPreference(defaultMode: desired);
      },
      (value) {
        writeFailure = null;
        _pending = null;
        preference = _confirmed = value;
      },
    );
    final committed = await _persist(_account!);
    if (!matchesSession(session) || _pending == null || committed) return;
    _pending = null;
    preference = previous;
    writeFailure = const CacheFailure();
  }

  TransportationMode? _mode(Object? value) =>
      TransportationMode.values.where((mode) => mode.code == value).firstOrNull;

  Future<bool> _persist(String owner) async =>
      await cache?.write(
        owner,
        _cacheKey,
        _confirmed == null
            ? null
            : {
                'confirmed': _confirmed?.defaultMode?.code,
                'pending': _pending?.code,
              },
      ) ??
      false;
}
