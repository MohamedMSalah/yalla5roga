import 'dart:async';

import 'package:yalla_5roga/core/media/media_upload_service.dart';

import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/app_error_feedback.dart';
import 'package:yalla_5roga/core/error/error_blueprint_logger.dart';
import 'package:yalla_5roga/core/error/error_context.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/monitoring/analytics_service.dart';
import 'package:yalla_5roga/core/monitoring/crashlytics_service.dart';
import 'package:yalla_5roga/core/monitoring/performance_service.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';
import 'package:yalla_5roga/features/auth/domain/entities/phone_verification.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/core/media/media_reference.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider({required this.repository, this.purgeDeletedAccount});

  final AuthRepository repository;
  final Future<void> Function(String userId)? purgeDeletedAccount;

  User? _user;
  bool _isLoading = false;
  String? _errorMessage;
  String? _errorCode;
  bool _isLogin = true;
  bool _agreeTerms = false;
  bool _restoredAccountNeedsSync = false;
  Future<bool>? _accountSynchronization;

  User? get user => _user;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get errorCode => _errorCode;
  bool get isAuthenticated => _user != null;
  bool get isLogin => _isLogin;
  bool get agreeTerms => _agreeTerms;

  void setLogin(bool value) {
    if (_isLogin == value) return;
    _isLogin = value;
    notifyListeners();
  }

  void setAgreeTerms(bool value) {
    if (_agreeTerms == value) return;
    _agreeTerms = value;
    notifyListeners();
  }

  void resetAuthForm({bool toLogin = true}) {
    if (toLogin) _isLogin = true;
    _agreeTerms = false;
    _errorMessage = null;
    _errorCode = null;
    _isLoading = false;
    notifyListeners();
  }

  Future<bool> saveSignupPhoto(MediaUploadService uploads, String path) async {
    try {
      final image = await uploads.uploadLocalImage(
        path: path,
        purpose: MediaPurpose.profile,
      );
      final ok = await syncProfileToBackend(imageUrl: image.reference);
      if (!ok) unawaited(uploads.deleteMediaReference(image.reference));
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteAccount({
    String? currentPassword,
    String? phoneProof,
  }) async {
    final userId = _user?.id;
    if (_isLoading || userId == null) return false;
    _isLoading = true;
    notifyListeners();
    try {
      final result = await repository.deleteAccount(
        currentPassword: currentPassword,
        phoneProof: phoneProof,
      );
      return await result.fold<Future<bool>>(
        (failure) async {
          _reportFailure(failure, context: 'deleteAccount');
          return false;
        },
        (_) async {
          await _clearDeletedSession(userId);
          return true;
        },
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _clearDeletedSession(String userId) async {
    await logout();
    try {
      await purgeDeletedAccount?.call(userId);
    } catch (_) {
      _reportFailure(
        const CacheFailure('Account cache could not be cleared'),
        context: 'purgeDeletedAccount',
      );
    }
  }

  Future<void> restoreSession() async {
    final hasFirebase = repository.hasFirebaseSession;
    final result = await repository.getCachedUser();
    _user = result.fold<User?>((_) => null, (user) => user);
    if (!hasFirebase || _user == null) {
      _user = null;
      await repository.logout();
    }
    _restoredAccountNeedsSync = _user != null;
    notifyListeners();
  }

  /// Deferred until cached shell content is visible. A successful restore sync
  /// runs once; later resumes and profile reads cannot repeat it.
  Future<bool> synchronizeRestoredAccount() {
    if (!_restoredAccountNeedsSync || _user == null) return Future.value(false);
    return _accountSynchronization ??= _synchronizeRestoredAccount()
        .whenComplete(() => _accountSynchronization = null);
  }

  Future<bool> _synchronizeRestoredAccount() async {
    final uid = _user?.id;
    final result = await repository.syncProfileToBackend();
    if (_user?.id != uid) return false;
    return result.fold<Future<bool>>(
      (failure) async {
        if (uid != null && failure.code == 'ACCOUNT_DELETION_ACCEPTED') {
          await _clearDeletedSession(uid);
        }
        return false;
      },
      (user) async {
        _restoredAccountNeedsSync = false;
        _user = user;
        notifyListeners();
        return true;
      },
    );
  }

  Future<bool> login({required String phone, required String password}) {
    final e164 = PhoneNumberUtils.canonicalize(phone);
    unawaited(
      AnalyticsService.instance.loginStarted(isLogin: true, method: 'email'),
    );
    return PerformanceService.instance.trace(
      'login_phone',
      () => _run(
        () => repository.login(phone: e164, password: password),
        context: 'login',
      ),
    );
  }

  Future<bool> register({
    required String name,
    required String password,
    required String phone,
    required String phoneProof,
  }) async {
    final e164 = PhoneNumberUtils.canonicalize(phone);
    unawaited(
      AnalyticsService.instance.loginStarted(isLogin: false, method: 'phone'),
    );
    return PerformanceService.instance.trace(
      'register_phone',
      () => _run(
        () => repository.register(
          name: name.trim(),
          password: password,
          phone: e164,
          phoneProof: phoneProof,
        ),
        context: 'register',
      ),
    );
  }

  bool get hasPasswordProvider => repository.hasPasswordProvider;

  /// Neon password accounts or legacy Firebase password provider.
  bool get hasPassword =>
      (_user?.hasPassword ?? false) || repository.hasPasswordProvider;

  Future<void>? _profileRefresh;

  Future<void> refreshProfile() => _profileRefresh ??= _refreshProfile()
      .whenComplete(() => _profileRefresh = null);

  Future<void> setLocationOnboardingCompleted(bool completed) async {
    final current = _user;
    if (current == null || current.locationOnboardingCompleted == completed) {
      return;
    }
    final updated = current.copyWith(locationOnboardingCompleted: completed);
    _user = updated;
    notifyListeners();
    try {
      await repository.saveUser(updated);
    } catch (_) {
      // Best-effort local profile cache sync; backend remains authoritative.
    }
  }

  Future<void> _refreshProfile() async {
    final uid = _user?.id;
    if (uid == null) return;
    final result = await repository.refreshProfile();
    if (_user?.id != uid) return;
    result.fold(
      (failure) => _reportFailure(failure, context: 'refreshProfile'),
      (user) {
        if (_user == user) return;
        _user = user;
        notifyListeners();
      },
    );
  }

  Future<bool> updateProfile({
    String? phone,
    String? imageUrl,
    String? name,
  }) async {
    if (_user == null) return false;
    // Phone changes must go through a verified WhatsApp change challenge.
    if (phone != null && phone.trim().isNotEmpty) {
      final updated = _user!.copyWith(
        phone: phone,
        imageUrl: imageUrl,
        name: name,
      );
      final result = await repository.saveUser(updated);
      return result.fold(
        (failure) {
          _errorMessage = failure.message;
          _errorCode = failure is AuthFailure ? failure.code : null;
          _reportFailure(failure, context: 'updateProfile');
          notifyListeners();
          return false;
        },
        (user) {
          _user = user;
          notifyListeners();
          return true;
        },
      );
    }

    _isLoading = true;
    _errorMessage = null;
    _errorCode = null;
    notifyListeners();

    final result = await repository.updateProfileData(
      name: name,
      imageUrl: imageUrl,
    );
    return result.fold(
      (failure) {
        _isLoading = false;
        _errorMessage = failure.message;
        _errorCode = failure is AuthFailure ? failure.code : null;
        _reportFailure(failure, context: 'updateProfile');
        notifyListeners();
        return false;
      },
      (user) {
        _user = user;
        _isLoading = false;
        notifyListeners();
        return true;
      },
    );
  }

  Future<bool> confirmPassword(String password) async {
    _isLoading = true;
    _errorMessage = null;
    _errorCode = null;
    notifyListeners();

    final result = await repository.confirmPassword(password: password);
    return result.fold(
      (failure) {
        _isLoading = false;
        _errorMessage = failure.message;
        _errorCode = failure is AuthFailure ? failure.code : null;
        _reportFailure(failure, context: 'confirmPassword');
        notifyListeners();
        return false;
      },
      (_) {
        _isLoading = false;
        notifyListeners();
        return true;
      },
    );
  }

  Future<ProfileUpdateResult> saveProfileEdits({
    String? name,
    String? imagePath,
    required MediaUploadService Function() mediaUploads,
    required bool Function() isActive,
  }) async {
    final previousImage = user?.imageUrl;
    final wantsNewImage = imagePath != null && imagePath != previousImage;
    String? imageRef;
    if (wantsNewImage) {
      try {
        imageRef = isLocalFilePath(imagePath)
            ? (await mediaUploads().uploadLocalImage(
                path: imagePath,
                purpose: MediaPurpose.profile,
              )).reference
            : imagePath;
      } catch (_) {
        return ProfileUpdateResult.imageUploadFailed;
      }
    }

    if (!isActive()) return ProfileUpdateResult.failed;
    final success = await syncProfileToBackend(
      name: name == user?.name ? null : name,
      imageUrl: imageRef,
    );
    if (!isActive() || !success) return ProfileUpdateResult.failed;
    if (wantsNewImage &&
        isMediaReference(previousImage) &&
        previousImage != imageRef) {
      unawaited(mediaUploads().deleteMediaReference(previousImage));
    }
    return ProfileUpdateResult.saved;
  }

  Future<bool> syncProfileToBackend({
    String? name,
    String? phone,
    String? imageUrl,
  }) async {
    final result = await repository.syncProfileToBackend(
      name: name,
      phone: phone == null ? null : PhoneNumberUtils.canonicalize(phone),
      imageUrl: imageUrl,
    );
    return result.fold(
      (failure) {
        // Backend may be a placeholder; keep Firebase/local success intact.
        _reportFailure(failure, context: 'syncProfileToBackend');
        return false;
      },
      (user) {
        _user = user;
        notifyListeners();
        return true;
      },
    );
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _errorCode = null;
    notifyListeners();

    final result = await repository.updatePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    return result.fold(
      (failure) {
        _isLoading = false;
        _errorMessage = failure.message;
        _errorCode = failure is AuthFailure ? failure.code : null;
        _reportFailure(failure, context: 'changePassword');
        notifyListeners();
        return false;
      },
      (user) {
        _user = user;
        _isLoading = false;
        notifyListeners();
        return true;
      },
    );
  }

  Future<bool> changePhoneNumber({
    required String phone,
    required String phoneProof,
  }) => _run(
    () => repository.updatePhoneNumber(
      phone: PhoneNumberUtils.canonicalize(phone),
      phoneProof: phoneProof,
    ),
    context: 'changePhoneNumber',
  );

  Future<void> logout() async {
    _restoredAccountNeedsSync = false;
    final result = await repository.logout();
    result.fold((failure) {
      _errorMessage = failure.message;
      _reportFailure(failure, context: 'logout');
    }, (_) {});
    _user = null;
    await CrashlyticsService.instance.setUserId(null);
    await AnalyticsService.instance.setUserId(null);
    resetAuthForm();
  }

  /// Auth does not use [guardRemote], so blueprint logging happens here once.
  void _reportFailure(Failure failure, {required String context}) {
    ErrorBlueprintLogger.log(
      error: failure is AuthFailure
          ? AuthException(failure.message, failure.code, failure.statusCode)
          : ServerException(failure.message, failure.code, failure.statusCode),
      context: ErrorContext(
        feature: 'Auth',
        layer: 'Provider',
        operation: context,
        statusCode: failure.statusCode,
      ),
    );
    AppErrorFeedback.report(failure, kind: AppErrorKind.send, context: context);
  }

  Future<bool> _run(
    Future<Either<Failure, User>> Function() action, {
    required String context,
  }) async {
    if (_isLoading) return false;
    _isLoading = true;
    _errorMessage = null;
    _errorCode = null;
    notifyListeners();

    try {
      final result = await action();
      final success = result.fold(
        (failure) {
          _errorMessage = failure.message;
          _errorCode =
              failure.code ??
              (failure is AuthFailure
                  ? AuthErrorCodes.verificationFailed
                  : 'unexpected');
          // Cancelled social sign-in is not an error worth reporting.
          if (_errorCode != AuthErrorCodes.cancelled) {
            _reportFailure(failure, context: context);
            unawaited(AnalyticsService.instance.loginFailed(code: _errorCode));
          }
          notifyListeners();
          return false;
        },
        (user) {
          _user = user;
          notifyListeners();
          return true;
        },
      );
      if (success && _user != null) {
        await CrashlyticsService.instance.setUserId(_user!.id);
        await AnalyticsService.instance.setUserId(_user!.id);
        unawaited(AnalyticsService.instance.loginSuccess());
      }
      return success;
    } catch (error, stack) {
      debugPrint('[AuthProvider] unexpected: ${error.runtimeType}');
      unawaited(
        CrashlyticsService.instance.recordError(
          error,
          stack,
          reason: 'auth_provider_$context',
        ),
      );
      _errorCode = 'unexpected';
      _errorMessage = 'Something went wrong. Please try again.';
      ErrorBlueprintLogger.log(
        error: error,
        stackTrace: stack,
        context: ErrorContext(
          feature: 'Auth',
          layer: 'Provider',
          operation: context,
        ),
      );
      AppErrorFeedback.report(
        const AuthFailure('Unexpected error'),
        kind: AppErrorKind.send,
        context: context,
      );
      unawaited(AnalyticsService.instance.loginFailed(code: _errorCode));
      notifyListeners();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}

enum ProfileUpdateResult { saved, failed, imageUploadFailed }
