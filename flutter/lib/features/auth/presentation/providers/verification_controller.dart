import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/security/verification_session.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';

import '../../domain/entities/whatsapp_failure.dart';
import 'auth_provider.dart';
import 'verification_state.dart';

/// Route-scoped. Only this owner reads credentials or completes navigation.
class VerificationController extends ChangeNotifier {
  VerificationController({
    required this.auth,
    required this.phone,
    required this.purpose,
    required this.language,
    required this.finish,
    required this.canChange,
    this.currentPhoneProof,
    this.recoveryToken,
    this.restoreRecovery,
    this.store = const VerificationSessionStore(),
    DateTime Function()? clock,
  }) : owner = auth.user?.id,
       now = clock ?? DateTime.now;

  final AuthProvider auth;
  final String phone, purpose, language;
  final String? owner, currentPhoneProof, recoveryToken;
  final ValueChanged<String>? restoreRecovery;
  final bool canChange;
  final void Function(String? token, bool change) finish;
  final VerificationSessionStore store;
  final DateTime Function() now;

  VerificationStatus _status = VerificationStatus.starting;
  VerificationAction? _launching;
  PhoneShare? _share;
  DateTime? _expiry, _retryAt;
  int? _attemptsRemaining;
  bool _canRetry = true;
  Timer? _poll, _tick;
  int _epoch = 0, _delay = 1;
  bool _active = true, _disposed = false, _checking = false, _started = false;
  Map<String, dynamic>? _pending;
  Future<void>? _cleanup, _saving;

  String get _key => 'wa.pending.$purpose';
  bool _current(int version) => !_disposed && _epoch == version;
  bool get _sameOwner => auth.user?.id == owner;
  int _remaining(DateTime? end) => end == null
      ? 0
      : max(0, (end.difference(now()).inMilliseconds / 1000).ceil());
  int get _seconds => _remaining(_expiry);
  bool get _pollable => switch (_status) {
    VerificationStatus.waiting ||
    VerificationStatus.sharing ||
    VerificationStatus.processingContact ||
    VerificationStatus.phoneMismatch ||
    VerificationStatus.unavailable ||
    VerificationStatus.installFailed ||
    VerificationStatus.reconnecting ||
    VerificationStatus.offline ||
    VerificationStatus.checking => _pending != null,
    _ => false,
  };

  VerificationState get state => VerificationState(
    _status,
    seconds: _seconds,
    cooldown: _retryAt == null ? null : _remaining(_retryAt),
    attemptsRemaining: _attemptsRemaining,
    canRetry: _canRetry,
    canChange: canChange && purpose != 'delete',
    share: _share,
    canInstall: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
    busy: _launching,
  );

  void _stop() {
    _epoch++;
    _poll?.cancel();
    _tick?.cancel();
    _checking = false;
    _launching = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    super.dispose();
  }

  void lifecycle(bool active) {
    _active = active;
    _poll?.cancel();
    if (!active || _disposed) return;
    _delay = 1;
    _refresh();
    if (_pollable) {
      unawaited(
        _check(
          manual:
              _status == VerificationStatus.sharing &&
              _share == PhoneShare.accepted,
        ),
      );
    }
  }

  void _refresh() {
    if (!_active || _disposed) return;
    if (_pending != null &&
        _expiry != null &&
        _seconds == 0 &&
        _status != VerificationStatus.limited &&
        state.canCancel &&
        _status != VerificationStatus.starting) {
      _fail(WhatsAppFailure.expired);
      return;
    }
    if (_status == VerificationStatus.limited && _remaining(_retryAt) == 0) {
      _tick?.cancel();
    }
    notifyListeners();
  }

  void _clock() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  Future<void> _clear() async {
    try {
      await store.clear(_key);
    } catch (_) {
      // Terminal proofs are also invalidated by the server.
    }
  }

  Map<String, dynamic> _proof(Map<String, dynamic> data) => {
    'id': data['id'],
    'credential': data['credential'],
  };
  Future<void> _revoke(Map<String, dynamic> data) async {
    try {
      await auth.repository
          .whatsapp('/cancel', _proof(data))
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Offline cancellation still discards the local capability.
    }
  }

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    await _createOrRestore();
  }

  Future<void> _createOrRestore() async {
    _stop();
    final version = _epoch;
    _status = VerificationStatus.starting;
    _retryAt = null;
    _share = null;
    _attemptsRemaining = null;
    _canRetry = true;
    _delay = 1;
    notifyListeners();
    var storage = true;
    try {
      if (!_sameOwner) throw WhatsAppFailure.session;
      if (PhoneNumberUtils.normalizeInternationalOrLocal(phone) == null) {
        throw WhatsAppFailure.invalidPhone;
      }
      final saved = await store.read(_key);
      if (!_current(version)) return;
      if (!_sameOwner) throw WhatsAppFailure.session;
      final cached = restoreVerification(saved, owner, phone, purpose);
      if (cached != null) {
        _pending = cached;
        if (purpose == 'recovery') {
          restoreRecovery?.call(cached['recoveryToken'] as String);
        }
      } else {
        if (saved != null) await store.clear(_key);
        if (!_current(version)) return;
        final session = await store.installation();
        if (!_current(version)) return;
        if (!_sameOwner) throw WhatsAppFailure.session;
        storage = false;
        final data = await auth.repository
            .whatsapp('', {
              'phone': phone,
              'purpose': purpose,
              'language': language == 'ar' ? 'ar' : 'en',
              'session': session,
              if (currentPhoneProof != null)
                'currentPhoneProof': currentPhoneProof,
            })
            .timeout(const Duration(seconds: 30));
        if (!validChallenge(data)) throw WhatsAppFailure.internal;
        if (!_current(version) || !_sameOwner) {
          await _revoke(data);
          if (_current(version)) _fail(WhatsAppFailure.session);
          return;
        }
        _pending = {
          ...data,
          'owner': owner,
          'phone': phone,
          'purpose': purpose,
          if (recoveryToken != null) 'recoveryToken': recoveryToken,
        };
        storage = true;
        _saving = store.save(_key, _pending!);
        await _saving;
        _saving = null;
      }
      if (!_current(version)) return;
      if (!_sameOwner) throw WhatsAppFailure.session;
      _expiry = DateTime.parse(_pending!['expiresAt']);
      if (_seconds == 0) throw WhatsAppFailure.expired;
      _status = VerificationStatus.waiting;
      _clock();
      notifyListeners();
      if (cached == null && _active) await _launch(VerificationAction.open);
      if (_current(version)) await _check();
    } catch (e) {
      if (!_current(version)) return;
      _saving = null;
      _error(e, storage: storage);
    }
  }

  void _error(Object e, {bool storage = false}) {
    if (e is VerificationCooldown) _retryAt = now().add(e.delay);
    _fail(switch (e) {
      WhatsAppFailure f => f,
      VerificationCooldown() => WhatsAppFailure.limited,
      TimeoutException() => WhatsAppFailure.timeout,
      _ => storage ? WhatsAppFailure.storage : WhatsAppFailure.internal,
    });
  }

  void _fail(WhatsAppFailure reason, {bool mismatch = false}) {
    _stop();
    _status = switch (reason) {
      WhatsAppFailure.offline => VerificationStatus.offline,
      WhatsAppFailure.unreachable ||
      WhatsAppFailure.service => VerificationStatus.service,
      WhatsAppFailure.timeout => VerificationStatus.timeout,
      WhatsAppFailure.invalidPhone => VerificationStatus.invalidPhone,
      WhatsAppFailure.limited => VerificationStatus.limited,
      WhatsAppFailure.expired => VerificationStatus.expired,
      WhatsAppFailure.cancelled => VerificationStatus.cancelled,
      WhatsAppFailure.consumed => VerificationStatus.consumed,
      WhatsAppFailure.launch => VerificationStatus.unavailable,
      WhatsAppFailure.attestation => VerificationStatus.attestation,
      WhatsAppFailure.session => VerificationStatus.session,
      WhatsAppFailure.permission => VerificationStatus.permission,
      WhatsAppFailure.rejected =>
        mismatch ? VerificationStatus.failed : VerificationStatus.invalid,
      WhatsAppFailure.internal => VerificationStatus.internal,
      WhatsAppFailure.storage => VerificationStatus.storage,
    };
    if (_pending != null &&
        const {
          WhatsAppFailure.expired,
          WhatsAppFailure.cancelled,
          WhatsAppFailure.consumed,
          WhatsAppFailure.rejected,
          WhatsAppFailure.session,
        }.contains(reason)) {
      _pending = null;
      _expiry = null;
      _cleanup = _clear();
    }
    if (_retryAt != null ||
        (_pending != null &&
            _expiry != null &&
            _status != VerificationStatus.limited)) {
      _clock();
    }
    notifyListeners();
  }

  Future<void> _launch(VerificationAction action) async {
    final data = _pending;
    if (data == null || _launching != null) return;
    if (!_sameOwner) {
      _fail(WhatsAppFailure.session);
      return;
    }
    if (_seconds == 0) {
      _fail(WhatsAppFailure.expired);
      return;
    }
    final version = _epoch;
    _launching = action;
    notifyListeners();
    final install = action == VerificationAction.install;
    var opened = false;
    try {
      opened =
          await (install
                  ? store.install()
                  : store.launch(
                      data,
                      draft:
                          _share == null || action == VerificationAction.resend,
                    ))
              .timeout(const Duration(seconds: 10));
    } catch (_) {
      opened = false;
    }
    if (!_current(version)) return;
    _launching = null;
    if (!opened) {
      _status = install
          ? VerificationStatus.installFailed
          : VerificationStatus.unavailable;
    } else if (!install) {
      _status = _share == null
          ? VerificationStatus.waiting
          : VerificationStatus.sharing;
    }
    notifyListeners();
  }

  Future<void> _check({bool manual = false}) async {
    if (_disposed || !_active || !_pollable) return;
    if (_checking) {
      // A manual check can join the active poll without sending a second request.
      if (manual) {
        _status = VerificationStatus.checking;
        notifyListeners();
      }
      return;
    }
    if (_seconds == 0) {
      _fail(WhatsAppFailure.expired);
      return;
    }
    if (!_sameOwner) {
      _fail(WhatsAppFailure.session);
      return;
    }
    _poll?.cancel();
    _checking = true;
    final version = _epoch;
    if (manual) {
      _status = VerificationStatus.checking;
      notifyListeners();
    }
    try {
      final result = await auth.repository
          .whatsapp('/status', _proof(_pending!))
          .timeout(const Duration(seconds: 15));
      if (!_current(version)) return;
      if (!_active) {
        if (_status == VerificationStatus.checking) {
          _status = VerificationStatus.waiting;
        }
        return;
      }
      if (!_sameOwner) throw WhatsAppFailure.session;
      if (_seconds == 0) throw WhatsAppFailure.expired;
      switch (result['state']) {
        case 'VERIFIED':
          await _complete();
          return;
        case 'PENDING':
          final phase = result['phase'] as String?;
          final contactStatus = result['contactRequestStatus'] as String?;
          final attempts = result['attempts'];
          final maxAttempts = result['maxAttempts'];
          if (attempts is int && maxAttempts is int) {
            _attemptsRemaining = max(0, maxAttempts - attempts);
            _canRetry = _attemptsRemaining! > 0;
          }
          if (phase == 'CONTACT_RECEIVED') {
            _share = PhoneShare.accepted;
            if (_status != VerificationStatus.unavailable &&
                _status != VerificationStatus.installFailed) {
              _status = VerificationStatus.processingContact;
            }
          } else if (phase == 'PHONE_MISMATCH') {
            _share = result['phoneRequired'] == true
                ? _resolvePhoneShare(result['phoneShareRequest'], contactStatus)
                : null;
            if (_status != VerificationStatus.unavailable &&
                _status != VerificationStatus.installFailed) {
              _status = VerificationStatus.phoneMismatch;
            }
          } else if (phase == 'WAITING_FOR_CONTACT_SHARE' ||
              result['phoneRequired'] == true) {
            _share = _resolvePhoneShare(
              result['phoneShareRequest'],
              contactStatus,
            );
            if (_status != VerificationStatus.unavailable &&
                _status != VerificationStatus.installFailed) {
              _status = VerificationStatus.sharing;
            }
          } else {
            _share = null;
            if (_status != VerificationStatus.unavailable &&
                _status != VerificationStatus.installFailed) {
              _status = VerificationStatus.waiting;
            }
          }
        case 'FAILED':
          final reason = result['failureReason'] as String?;
          if (reason == 'PHONE_MISMATCH' || reason == 'MAX_ATTEMPTS') {
            _canRetry = false;
            _attemptsRemaining = 0;
          }
          _fail(WhatsAppFailure.rejected, mismatch: true);
          return;
        case 'CANCELLED':
          throw WhatsAppFailure.cancelled;
        case 'CONSUMED':
          throw WhatsAppFailure.consumed;
        case 'EXPIRED':
          throw WhatsAppFailure.expired;
        default:
          throw WhatsAppFailure.internal;
      }
    } catch (e) {
      if (!_current(version)) return;
      if (e is TimeoutException || e is WhatsAppFailure && e.transient) {
        _status = VerificationStatus.reconnecting;
      } else {
        _error(e);
        return;
      }
    } finally {
      if (_current(version)) _checking = false;
    }
    if (!_current(version)) return;
    notifyListeners();
    if (_active) {
      _poll = Timer(Duration(seconds: _delay), _check);
      _delay = min(8, _delay * 2);
    }
  }

  PhoneShare _resolvePhoneShare(Object? requestState, String? contactStatus) =>
      switch (requestState ?? contactStatus) {
        'ACCEPTED' ||
        'SENT' ||
        'RECEIVED' ||
        'COMPLETED' => PhoneShare.accepted,
        'PENDING' => PhoneShare.pending,
        _ => PhoneShare.unavailable,
      };

  Future<void> _complete() async {
    _stop();
    final version = _epoch;
    final data = _pending!;
    _status = VerificationStatus.success;
    notifyListeners();
    await _clear();
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!_current(version)) return;
    if (!_sameOwner) {
      _fail(WhatsAppFailure.session);
      return;
    }
    if (_seconds == 0) {
      _fail(WhatsAppFailure.expired);
      return;
    }
    finish("${data['id']}.${data['credential']}", false);
  }

  Future<void> _leave({bool change = false, bool restart = false}) async {
    if (!state.canCancel) return;
    _stop();
    final version = _epoch;
    _status = restart && _pending == null
        ? VerificationStatus.starting
        : VerificationStatus.closing;
    notifyListeners();
    await _cleanup;
    _cleanup = null;
    if (!_current(version)) return;
    final old = _pending;
    if (old != null) {
      try {
        await _saving;
      } catch (_) {
        /* Still revoke the server challenge. */
      }
      if (!_current(version)) return;
      await _revoke(old);
      await _clear();
      _pending = null;
      _expiry = null;
    }
    if (!_current(version)) return;
    if (restart) {
      await _createOrRestore();
    } else {
      finish(null, change);
    }
  }

  Future<void> act(VerificationAction action) async {
    if (_disposed || !state.enabled(action)) return;
    if (action != VerificationAction.cancel &&
        !state.actions.contains(action)) {
      return;
    }
    switch (action) {
      case VerificationAction.cancel:
        await _leave();
      case VerificationAction.change:
        await _leave(change: true);
      case VerificationAction.check:
        await _check(manual: true);
      case VerificationAction.open ||
          VerificationAction.reopen ||
          VerificationAction.resend ||
          VerificationAction.install:
        await _launch(action);
      case VerificationAction.retry:
        if (_pending != null && _status != VerificationStatus.storage) {
          _retryAt = null;
          _status = VerificationStatus.waiting;
          _clock();
          await _check(manual: true);
        } else {
          await _leave(restart: true);
        }
      case VerificationAction.restart:
        await _leave(restart: true);
      case VerificationAction.later || VerificationAction.checking:
        return;
    }
  }
}
