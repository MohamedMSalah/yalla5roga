import 'package:yalla_5roga/core/utils/digit_utils.dart';

/// Centralized Egyptian (+20) and international phone number normalization.
abstract final class PhoneNumberUtils {
  static const String egyptCountryCode = '+20';

  /// Length of an Egyptian mobile number without the leading trunk zero (`10XXXXXXXX`).
  static const int egyptNationalLength = 10;

  /// Maximum editable length for Egyptian mobile input (`010XXXXXXXX` or `10XXXXXXXX`).
  static const int egyptMaxInputLength = 11;

  static final RegExp _egyptWithoutZero = RegExp(r'^1[0125]\d{8}$');
  static final RegExp _egyptWithZero = RegExp(r'^01[0125]\d{8}$');
  static final RegExp _asciiLetter = RegExp(r'[a-zA-Z]');
  static final RegExp _e164Body = RegExp(r'^[1-9]\d{6,14}$');
  static final RegExp _callingCode = RegExp(r'^\+[1-9]\d{0,2}$');

  /// Validates and normalizes an Egyptian mobile number to E.164 (`+201[0125]XXXXXXXX`).
  ///
  /// Accepts 10 digits starting with `10`/`11`/`12`/`15` or 11 digits starting with
  /// `010`/`011`/`012`/`015`, with optional `+20`, `0020`, or `20` prefix and
  /// Western, Arabic-Indic, or Persian digits.
  static String? tryNormalizeEgyptian(String? value) {
    if (value == null) return null;
    final raw = value.trim();
    if (raw.isEmpty || _asciiLetter.hasMatch(raw)) return null;

    final digits = DigitUtils.westernDigitsOnly(raw);
    final String local;
    if (raw.startsWith('+')) {
      if (!digits.startsWith('20')) return null;
      local = digits.substring(2);
    } else if (digits.startsWith('0020')) {
      local = digits.substring(4);
    } else if (digits.startsWith('20') && digits.length >= 12) {
      local = digits.substring(2);
    } else {
      local = digits;
    }

    if (_egyptWithoutZero.hasMatch(local)) {
      return '$egyptCountryCode$local';
    }
    if (_egyptWithZero.hasMatch(local)) {
      return '$egyptCountryCode${local.substring(1)}';
    }
    return null;
  }

  static bool isValidEgyptian(String? value) =>
      tryNormalizeEgyptian(value) != null;

  /// Returns national Egyptian digits without `+20` / `0020` / single leading `0`.
  static String localEgyptianDigits(String value) {
    final digits = DigitUtils.westernDigitsOnly(value);
    var local = digits.startsWith('0020')
        ? digits.substring(4)
        : (digits.startsWith('20') && digits.length >= 12
              ? digits.substring(2)
              : digits);
    if (local.startsWith('0') &&
        !local.startsWith('00') &&
        local.length <= egyptMaxInputLength) {
      local = local.substring(1);
    }
    return local;
  }

  /// Always returns `+20` followed by normalized Egyptian local digits.
  static String normalizeEgyptian(String value) =>
      tryNormalizeEgyptian(value) ??
      '$egyptCountryCode${localEgyptianDigits(value)}';

  /// Normalizes Egyptian local/prefixed numbers using strict mobile rules and
  /// preserves existing international rules for all other countries.
  static String? normalizeInternationalOrLocal(
    String value, {
    String? callingCode,
  }) {
    final raw = value.trim();
    if (raw.isEmpty || _asciiLetter.hasMatch(raw)) return null;
    final digits = DigitUtils.westernDigitsOnly(raw);
    if (raw.startsWith('+') || digits.startsWith('00')) {
      final international = raw.startsWith('+') ? digits : digits.substring(2);
      if (international.startsWith('20')) {
        return tryNormalizeEgyptian('+$international');
      }
      if (_e164Body.hasMatch(international)) {
        return '+$international';
      }
      return null;
    }
    if (callingCode != null && callingCode != egyptCountryCode) {
      if (!_callingCode.hasMatch(callingCode)) return null;
      // National trunk prefixes are omitted from international numbers.
      final national = callingCode == '+39'
          ? digits
          : digits.replaceFirst(RegExp(r'^0+'), '');
      return normalizeInternationalOrLocal('$callingCode$national');
    }
    return tryNormalizeEgyptian(raw);
  }

  /// Defensively normalizes Egyptian or international E.164 values before
  /// Auth, OTP, or API requests without mangling non-Egyptian E.164 numbers.
  static String canonicalize(String value) =>
      normalizeInternationalOrLocal(value) ?? normalizeEgyptian(value);
}
