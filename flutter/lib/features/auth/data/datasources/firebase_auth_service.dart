import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/features/auth/domain/entities/phone_verification.dart';

/// Firebase Auth adapter. Presentation must not import this type.
class FirebaseAuthService {
  FirebaseAuthService({fb.FirebaseAuth? auth})
    : _auth = auth ?? fb.FirebaseAuth.instance;

  static const _timeout = Duration(seconds: 15);
  final fb.FirebaseAuth _auth;
  fb.User? get currentUser => _auth.currentUser;

  /// Establishes a Firebase client session after backend email login/signup.
  ///
  /// Email passwords live in Neon; the API returns a custom token so the app
  /// can refresh Firebase ID tokens for Bearer auth.
  Future<fb.UserCredential> signInWithCustomToken(String customToken) async {
    try {
      return await _auth
          .signInWithCustomToken(customToken.trim())
          .timeout(_timeout);
    } on TimeoutException {
      throw const AuthException(
        'Connection timed out. Please try again.',
        AuthErrorCodes.timedOut,
      );
    } on fb.FirebaseAuthException catch (error) {
      throw _mapFirebaseAuthException(error);
    }
  }

  Future<String?> idToken({bool forceRefresh = false}) async {
    try {
      return await _auth.currentUser
          ?.getIdToken(forceRefresh)
          .timeout(_timeout);
    } on TimeoutException {
      throw const AuthException(
        'Connection timed out. Please try again.',
        AuthErrorCodes.timedOut,
      );
    } on fb.FirebaseAuthException catch (error) {
      throw _mapFirebaseAuthException(error);
    }
  }

  Future<void> debugPrintSwaggerIdToken() async {}

  bool get hasPasswordProvider {
    final user = _auth.currentUser;
    if (user == null) return false;
    return user.providerData.any((info) => info.providerId == 'password');
  }

  Future<fb.User> _requireUser() {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException(
        'Not signed in',
        AuthErrorCodes.missingVerification,
      );
    }
    return Future.value(user);
  }

  Future<void> reauthenticateWithPassword({required String password}) async {
    final user = await _requireUser();
    final email = user.email?.trim();
    if (email == null || email.isEmpty) {
      throw const AuthException(
        'No email on this account',
        AuthErrorCodes.invalidEmail,
      );
    }
    try {
      final credential = fb.EmailAuthProvider.credential(
        email: email,
        password: password,
      );
      await user.reauthenticateWithCredential(credential);
    } on TimeoutException {
      throw const AuthException(
        'Connection timed out. Please try again.',
        AuthErrorCodes.timedOut,
      );
    } on fb.FirebaseAuthException catch (error) {
      throw _mapFirebaseAuthException(error);
    }
  }

  Future<fb.User> updateDisplayName(String name) async {
    final user = await _requireUser();
    try {
      await user.updateDisplayName(name.trim());
      await user.reload();
      return _auth.currentUser ?? user;
    } on TimeoutException {
      throw const AuthException(
        'Connection timed out. Please try again.',
        AuthErrorCodes.timedOut,
      );
    } on fb.FirebaseAuthException catch (error) {
      throw _mapFirebaseAuthException(error);
    }
  }

  /// Sends a confirmation link to [newEmail]. Email changes after the user confirms.
  Future<void> requestEmailChange({
    required String newEmail,
    required String currentPassword,
  }) async {
    await reauthenticateWithPassword(password: currentPassword);
    final user = await _requireUser();
    try {
      await user.verifyBeforeUpdateEmail(newEmail.trim());
    } on TimeoutException {
      throw const AuthException(
        'Connection timed out. Please try again.',
        AuthErrorCodes.timedOut,
      );
    } on fb.FirebaseAuthException catch (error) {
      throw _mapFirebaseAuthException(error);
    }
  }

  Future<fb.User> updatePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await reauthenticateWithPassword(password: currentPassword);
    final user = await _requireUser();
    try {
      await user.updatePassword(newPassword);
      await user.reload();
      return _auth.currentUser ?? user;
    } on TimeoutException {
      throw const AuthException(
        'Connection timed out. Please try again.',
        AuthErrorCodes.timedOut,
      );
    } on fb.FirebaseAuthException catch (error) {
      throw _mapFirebaseAuthException(error);
    }
  }

  Future<void> signOut() async {
    try {
      await beforeSignOut?.call();
    } catch (error) {
      debugPrint(
        '[Notifications] Logout cleanup deferred: ${error.runtimeType}',
      );
    }

    await _auth.signOut().timeout(_timeout);
  }

  Future<void> Function()? beforeSignOut;

  static AuthException _mapFirebaseAuthException(
    fb.FirebaseAuthException error,
  ) {
    final code = error.code;
    switch (code) {
      case 'invalid-phone-number':
        return const AuthException(
          'Enter a valid Egyptian phone number',
          AuthErrorCodes.invalidPhone,
        );
      case 'too-many-requests':
        return const AuthException(
          'Too many attempts. Try again later',
          AuthErrorCodes.tooManyRequests,
        );
      case 'network-request-failed':
        return const AuthException(
          'Network error. Check your connection',
          AuthErrorCodes.network,
        );
      case 'app-not-authorized':
        return const AuthException(
          'App is not authorized for phone auth',
          AuthErrorCodes.appNotAuthorized,
        );
      case 'captcha-check-failed':
        return const AuthException(
          'Captcha check failed. Try again',
          AuthErrorCodes.captchaFailed,
        );
      case 'invalid-app-credential':
        return const AuthException(
          'App credential invalid. Check Firebase config',
          AuthErrorCodes.invalidAppCredential,
        );
      case 'invalid-email':
        return const AuthException(
          'Enter a valid email address',
          AuthErrorCodes.invalidEmail,
        );
      case 'email-already-in-use':
        return const AuthException(
          'This email is already registered. Try logging in instead.',
          AuthErrorCodes.emailAlreadyInUse,
        );
      case 'weak-password':
        return const AuthException(
          'Password is too weak',
          AuthErrorCodes.weakPassword,
        );
      case 'user-not-found':
        return const AuthException(
          'No account found for this email',
          AuthErrorCodes.userNotFound,
        );
      case 'wrong-password':
        return const AuthException(
          'Incorrect email or password. Check your details and try again.',
          AuthErrorCodes.wrongPassword,
        );
      case 'invalid-credential':
        return const AuthException(
          'Incorrect email or password. Check your details and try again.',
          AuthErrorCodes.invalidCredential,
        );
      case 'user-disabled':
        return const AuthException(
          'This account has been disabled. Contact support if you need help.',
          AuthErrorCodes.userDisabled,
        );
      case 'operation-not-allowed':
        return const AuthException(
          'This sign-in method is not available right now.',
          AuthErrorCodes.operationNotAllowed,
        );
      case 'account-exists-with-different-credential':
        return const AuthException(
          'An account already exists with a different sign-in method.',
          AuthErrorCodes.accountExistsWithDifferentCredential,
        );
      case 'credential-already-in-use':
        return const AuthException(
          'This phone number is already linked to another account.',
          AuthErrorCodes.credentialAlreadyInUse,
        );
      case 'provider-already-linked':
        return const AuthException(
          'This phone number is already linked to another account.',
          AuthErrorCodes.providerAlreadyLinked,
        );
      case 'requires-recent-login':
        return const AuthException(
          'Please sign in again to continue',
          AuthErrorCodes.requiresRecentLogin,
        );
      default:
        if (kDebugMode) {
          debugPrint('[FirebaseAuth] ${error.runtimeType}');
        }
        return AuthException(
          error.message ?? 'Authentication failed',
          code.isNotEmpty ? code : AuthErrorCodes.verificationFailed,
        );
    }
  }
}
