/// Only bounded reasons cross the network boundary. Never include provider text.
enum WhatsAppFailure implements Exception {
  offline,
  unreachable,
  timeout,
  service,
  invalidPhone,
  limited,
  expired,
  cancelled,
  consumed,
  launch,
  attestation,
  session,
  permission,
  rejected,
  internal,
  storage;

  bool get transient =>
      this == offline || this == unreachable || this == timeout;

  static WhatsAppFailure response(int? status, Object? code) =>
      switch ((status, code)) {
        (401, 'APP_CHECK_REQUIRED') => attestation,
        (401, 'VERIFICATION_INVALID') => rejected,
        (400, 'INVALID_PHONE') => invalidPhone,
        (503, 'WHATSAPP_UNAVAILABLE') => service,
        (401, _) => session,
        (403, _) => permission,
        (429, _) => limited,
        (408 || 504, _) => timeout,
        (502 || 503, _) => unreachable,
        _ => internal,
      };
}

/// Only present when the rate limiter supplied a trustworthy deadline.
class VerificationCooldown implements Exception {
  const VerificationCooldown(this.delay);
  final Duration delay;
  static Duration? parse(String? header, Object? code) {
    final seconds = int.tryParse(header ?? '');
    // The generic error middleware emits a placeholder for this DB limiter.
    if (seconds == null ||
        seconds <= 0 ||
        seconds > 86400 ||
        (code == 'VERIFICATION_RATE_LIMITED' && seconds == 2)) {
      return null;
    }
    return Duration(seconds: seconds);
  }
}
