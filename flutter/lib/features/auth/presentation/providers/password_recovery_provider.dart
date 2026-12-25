import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';

class PasswordRecoveryProvider extends ChangeNotifier {
  PasswordRecoveryProvider(this.repository);
  final AuthRepository repository;
  bool busy = false;
  bool _disposed = false;
  Failure? failure;
  String phone = '';
  String? _requestToken;
  String? get pendingRequest => _requestToken;
  void restoreRequest(String token) {
    if (!_disposed && !verified && !busy) _requestToken = token;
  }

  String? _resetToken;
  bool get verified => _resetToken != null;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<bool> _run(Future<bool> Function() action) async {
    if (busy || _disposed) return false;
    busy = true;
    failure = null;
    _notify();
    try {
      return await action();
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> send(String normalizedPhone) => _run(() async {
    final canonical = PhoneNumberUtils.canonicalize(normalizedPhone);
    final start = await repository.startPasswordRecovery(canonical);
    final token = start.fold((f) {
      failure = f;
      return null;
    }, (value) => value);
    if (token == null || _disposed) return false;
    phone = canonical;
    _requestToken = token;
    return true;
  });

  Future<bool> verify(String proof) => _run(() async {
    if (_requestToken == null) return false;
    final result = await repository.verifyPasswordRecovery(
      requestToken: _requestToken!,
      phoneProof: proof,
    );
    return result.fold(
      (f) {
        failure = f;
        if (f.statusCode == 401) restart();
        return false;
      },
      (token) {
        if (_disposed) return false;
        _resetToken = token;
        _requestToken = null;
        return true;
      },
    );
  });

  Future<bool> reset(String password, String confirmation) => _run(() async {
    if (_resetToken == null) return false;
    final result = await repository.resetRecoveredPassword(
      resetToken: _resetToken!,
      newPassword: password,
      confirmPassword: confirmation,
    );
    return result.fold(
      (f) {
        failure = f;
        if (f.statusCode == 401 || f.statusCode == 400) restart();
        return false;
      },
      (_) {
        restart();
        return true;
      },
    );
  });

  void restart() {
    _requestToken = null;
    _resetToken = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _requestToken = null;
    _resetToken = null;
    super.dispose();
  }
}
