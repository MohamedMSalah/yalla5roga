enum VerificationStatus {
  starting,
  waiting,
  checking,
  success,
  failed,
  expired,
  offline,
  reconnecting,
  service,
  limited,
  unavailable,
  sharing,
  invalid,
  timeout,
  invalidPhone,
  session,
  permission,
  attestation,
  cancelled,
  consumed,
  storage,
  internal,
  closing,
  installFailed,
  processingContact,
  phoneMismatch,
}

enum VerificationAction {
  open,
  check,
  cancel,
  change,
  retry,
  restart,
  later,
  reopen,
  install,
  resend,
  checking,
}

enum PhoneShare { pending, accepted, unavailable }

class VerificationState {
  const VerificationState(
    this.status, {
    this.seconds = 0,
    this.cooldown,
    this.attemptsRemaining,
    this.canRetry = true,
    this.canChange = false,
    this.canInstall = false,
    this.share,
    this.busy,
  });
  final VerificationStatus status;
  final PhoneShare? share;
  final int seconds;
  final int? cooldown;
  final int? attemptsRemaining;
  final bool canRetry, canChange, canInstall;
  final VerificationAction? busy;

  bool get canCancel =>
      status != VerificationStatus.success &&
      status != VerificationStatus.closing;
  bool enabled(VerificationAction action) => action == VerificationAction.cancel
      ? canCancel
      : action != VerificationAction.later &&
            action != VerificationAction.checking &&
            busy == null;

  List<VerificationAction> get actions {
    const cancel = VerificationAction.cancel;
    const change = VerificationAction.change;
    const retry = VerificationAction.retry;
    const restart = VerificationAction.restart;
    const open = VerificationAction.open;
    return switch (status) {
      VerificationStatus.starting ||
      VerificationStatus.success ||
      VerificationStatus.closing => [],
      VerificationStatus.waiting => [open, VerificationAction.check, cancel],
      VerificationStatus.checking => [VerificationAction.checking, cancel],
      VerificationStatus.processingContact => [
        VerificationAction.resend,
        VerificationAction.check,
        restart,
        cancel,
      ],
      VerificationStatus.expired ||
      VerificationStatus.invalid ||
      VerificationStatus.cancelled ||
      VerificationStatus.consumed => [restart, if (canChange) change, cancel],
      VerificationStatus.failed => [retry, if (canChange) change, cancel],
      VerificationStatus.phoneMismatch => [
        if (canRetry) VerificationAction.resend,
        restart,
        if (canChange) change,
        cancel,
      ],
      VerificationStatus.invalidPhone => [if (canChange) change, cancel],
      VerificationStatus.session ||
      VerificationStatus.permission ||
      VerificationStatus.reconnecting => [cancel],
      VerificationStatus.limited => [
        if (cooldown == 0) retry else VerificationAction.later,
        cancel,
      ],
      VerificationStatus.unavailable || VerificationStatus.installFailed => [
        VerificationAction.reopen,
        if (canInstall && status == VerificationStatus.unavailable)
          VerificationAction.install,
        cancel,
      ],
      VerificationStatus.sharing => [
        open,
        if (share == PhoneShare.unavailable) ...[
          VerificationAction.resend,
          restart,
        ] else
          VerificationAction.check,
        if (canChange) change,
        cancel,
      ],
      VerificationStatus.offline ||
      VerificationStatus.service ||
      VerificationStatus.attestation ||
      VerificationStatus.storage ||
      VerificationStatus.internal ||
      VerificationStatus.timeout => [retry, cancel],
    };
  }
}
