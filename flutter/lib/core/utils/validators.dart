import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/utils/digit_utils.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';

class Validators {
  const Validators._();

  static final RegExp _emailPattern = RegExp(
    r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$',
  );

  /// Uppercase, lowercase, digit, and symbol required.
  static final RegExp _passwordUpper = RegExp(r'[A-Z]');
  static final RegExp _passwordLower = RegExp(r'[a-z]');
  static final RegExp _passwordDigit = RegExp(r'[0-9]');
  static final RegExp _passwordSymbol = RegExp(r'[^A-Za-z0-9]');

  static String? required(String? value, L10n l10n) {
    if (value == null || value.trim().isEmpty) {
      return l10n.requiredField;
    }
    return null;
  }

  /// Display / full name: 3–30 characters after trim.
  static String? name(String? value, L10n l10n) {
    final requiredError = required(value, l10n);
    if (requiredError != null) return requiredError;
    final trimmed = value!.trim();
    if (trimmed.length < AppConstants.minNameLength) {
      return l10n.nameTooShort;
    }
    if (trimmed.length > AppConstants.maxNameLength) {
      return l10n.nameTooLong;
    }
    return null;
  }

  /// Outing / special-event title: 3–20 characters after trim.
  static String? outingName(String? value, L10n l10n) {
    final requiredError = required(value, l10n);
    if (requiredError != null) return requiredError;
    final trimmed = value!.trim();
    if (trimmed.length < AppConstants.minNameLength) {
      return l10n.nameTooShort;
    }
    if (trimmed.length > AppConstants.maxOutingNameLength) {
      return l10n.outingNameTooLong;
    }
    return null;
  }

  static const localPhoneLength = PhoneNumberUtils.egyptNationalLength;
  static const maxLocalPhoneLength = PhoneNumberUtils.egyptMaxInputLength;

  /// National number without `+20` / leading `0` (Western digits).
  static String localPhoneDigits(String value) =>
      PhoneNumberUtils.localEgyptianDigits(value);

  static String? phone(String? value, L10n l10n) {
    final requiredError = required(value, l10n);
    if (requiredError != null) return requiredError;
    if (PhoneNumberUtils.tryNormalizeEgyptian(value) != null) return null;
    final digits = DigitUtils.westernDigitsOnly(value!);
    final expectedLength = digits.startsWith('0')
        ? PhoneNumberUtils.egyptMaxInputLength
        : PhoneNumberUtils.egyptNationalLength;
    if (digits.length < expectedLength) {
      return l10n.phoneMustBe10Digits;
    }
    return l10n.invalidPhone;
  }

  /// Always returns E.164 with Western digits for Firebase / REST.
  static String normalizePhone(String value) =>
      PhoneNumberUtils.normalizeEgyptian(value);

  static String? normalizeGroupPhone(String value, {String? callingCode}) =>
      PhoneNumberUtils.normalizeInternationalOrLocal(
        value,
        callingCode: callingCode,
      );

  static bool isValidEgyptianPhone(String? value) =>
      PhoneNumberUtils.isValidEgyptian(value);

  static String? email(String? value, L10n l10n) {
    final requiredError = required(value, l10n);
    if (requiredError != null) return requiredError;
    final email = value!.trim();
    if (!_emailPattern.hasMatch(email)) {
      return l10n.invalidEmail;
    }
    return null;
  }

  /// Password: min length, upper, lower, digit, and symbol.
  static String? password(String? value, L10n l10n) {
    final requiredError = required(value, l10n);
    if (requiredError != null) return requiredError;
    final password = value!;
    if (password.length < AppConstants.minPasswordLength ||
        !_passwordUpper.hasMatch(password) ||
        !_passwordLower.hasMatch(password) ||
        !_passwordDigit.hasMatch(password) ||
        !_passwordSymbol.hasMatch(password)) {
      return l10n.passwordRequirements;
    }
    return null;
  }
}
