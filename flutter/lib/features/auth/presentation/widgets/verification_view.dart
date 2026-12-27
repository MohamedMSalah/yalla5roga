import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_icon_button.dart';

import '../providers/verification_state.dart';
import 'verification_icon.dart';

extension VerificationCopy on L10n {
  (String, String) verificationText(
    VerificationStatus status,
  ) => switch (status) {
    VerificationStatus.starting => (waStartingTitle, waStartingBody),
    VerificationStatus.waiting => (waWaitingTitle, waWaitingBody),
    VerificationStatus.checking => (waCheckingTitle, waCheckingBody),
    VerificationStatus.success => (waSuccessTitle, waSuccessBody),
    VerificationStatus.failed => (waFailedTitle, waFailedBody),
    VerificationStatus.expired => (waExpiredTitle, waExpiredBody),
    VerificationStatus.offline => (waOfflineTitle, waOfflineBody),
    VerificationStatus.reconnecting => (
      waReconnectingTitle,
      waReconnectingBody,
    ),
    VerificationStatus.service => (waServiceTitle, waServiceBody),
    VerificationStatus.limited => (waLimitedTitle, waLimitedBody),
    VerificationStatus.unavailable => (waUnavailableTitle, waUnavailableBody),
    VerificationStatus.sharing => (waSharingTitle, waSharingBody),
    VerificationStatus.invalid => (waInvalidTitle, waInvalidBody),
    VerificationStatus.timeout => (waTimeoutTitle, waTimeoutBody),
    VerificationStatus.invalidPhone => (
      waInvalidPhoneTitle,
      waInvalidPhoneBody,
    ),
    VerificationStatus.session => (waSessionTitle, waSessionBody),
    VerificationStatus.permission => (waPermissionTitle, waPermissionBody),
    VerificationStatus.attestation => (waAttestationTitle, waAttestationBody),
    VerificationStatus.cancelled => (waCancelledTitle, waCancelledBody),
    VerificationStatus.consumed => (waConsumedTitle, waConsumedBody),
    VerificationStatus.storage => (waStorageTitle, waStorageBody),
    VerificationStatus.internal => (waInternalTitle, waInternalBody),
    VerificationStatus.closing => (waClosingTitle, waClosingBody),
    VerificationStatus.installFailed => (
      waInstallFailedTitle,
      waInstallFailedBody,
    ),
    VerificationStatus.processingContact => (
      waProcessingContactTitle,
      waProcessingContactBody,
    ),
    VerificationStatus.phoneMismatch => (
      waPhoneMismatchTitle,
      waPhoneMismatchBody,
    ),
  };
  String verificationAction(VerificationAction action) => switch (action) {
    VerificationAction.open => waOpen,
    VerificationAction.check => waCheck,
    VerificationAction.cancel => waCancel,
    VerificationAction.change => waChange,
    VerificationAction.retry => waRetry,
    VerificationAction.restart => waRestart,
    VerificationAction.later => waLater,
    VerificationAction.reopen => waReopen,
    VerificationAction.install => waInstall,
    VerificationAction.resend => waResend,
    VerificationAction.checking => waChecking,
  };
}

class VerificationView extends StatelessWidget {
  const VerificationView({
    super.key,
    required this.state,
    required this.onAction,
  });
  final VerificationState state;
  final ValueChanged<VerificationAction> onAction;
  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final shareUnavailable =
        state.status == VerificationStatus.sharing &&
        state.share == PhoneShare.unavailable;
    final (title, description) = shareUnavailable
        ? (strings.waShareUnavailableTitle, strings.waShareUnavailable)
        : state.status == VerificationStatus.checking &&
              state.share == PhoneShare.accepted
        ? (strings.waRetryShareTitle, strings.waRetryShareBody)
        : strings.verificationText(state.status);
    final palette = context.palette;
    final actions = state.actions;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.compact,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  if (state.canCancel)
                    AppIconButton(
                      icon: Icons.arrow_back_rounded,
                      background: Colors.transparent,
                      borderColor: Colors.transparent,
                      foreground: palette.textPrimary,
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      onTap: () => onAction(VerificationAction.cancel),
                    )
                  else
                    const SizedBox(width: AppSizes.touchTarget),
                  Expanded(
                    child: Text(
                      strings.waPage,
                      textAlign: TextAlign.center,
                      style: context.texts.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSizes.touchTarget),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xl,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Align(
                      alignment: const Alignment(0, -.28),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.xl,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: VerificationIcon(
                                  status: state.status,
                                  label: title,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xl),
                              Semantics(
                                header: true,
                                liveRegion: true,
                                child: Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: context.texts.headlineSmall?.copyWith(
                                    color: palette.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.compact),
                              Text(
                                description,
                                textAlign: TextAlign.center,
                                style: context.texts.bodyLarge?.copyWith(
                                  color: palette.textSecondary,
                                  height: 1.5,
                                ),
                              ),
                              if (state.status == VerificationStatus.starting ||
                                  state.status ==
                                      VerificationStatus.closing) ...[
                                const SizedBox(height: AppSpacing.xxl),
                                const Center(child: VerificationSpinner()),
                              ],
                              if (!shareUnavailable &&
                                  _InfoCard.applies(state.status)) ...[
                                const SizedBox(height: AppSpacing.xl),
                                _InfoCard(state),
                              ],
                              if (actions.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.xxl),
                                for (final (index, action)
                                    in actions.indexed) ...[
                                  if (index > 0)
                                    const SizedBox(height: AppSpacing.compact),
                                  _ActionButton(
                                    action: action,
                                    state: state,
                                    index: index,
                                    onAction: onAction,
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard(this.state);
  final VerificationState state;
  static bool applies(VerificationStatus s) => const {
    VerificationStatus.waiting,
    VerificationStatus.sharing,
    VerificationStatus.phoneMismatch,
    VerificationStatus.failed,
    VerificationStatus.limited,
    VerificationStatus.reconnecting,
  }.contains(s);
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final status = state.status;
    final limited = status == VerificationStatus.limited;
    final reconnecting = status == VerificationStatus.reconnecting;
    final sharing = status == VerificationStatus.sharing;
    final mismatch = status == VerificationStatus.phoneMismatch;
    final seconds = limited ? state.cooldown : state.seconds;
    final detail = switch (status) {
      VerificationStatus.sharing => switch (state.share) {
        PhoneShare.pending => l.waSharePending,
        PhoneShare.accepted => l.waShareAccepted,
        _ => l.waShareUnavailable,
      },
      VerificationStatus.phoneMismatch => l.waPhoneMismatchHint,
      VerificationStatus.failed => l.waSamePhone,
      _ => null,
    };
    final heading = detail != null
        ? l.waChat
        : limited
        ? (seconds == null ? l.waWait : l.waRetryAfter)
        : l.waTime;
    final timer = seconds != null && detail == null && seconds > 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          p.brand.withValues(alpha: p.isDark ? .08 : .06),
          p.surface,
        ),
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: p.brandSoftBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.compact,
        ),
        child: Row(
          children: [
            if (sharing || mismatch || status == VerificationStatus.failed) ...[
              _badge(context),
              const SizedBox(width: AppSpacing.compact),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    heading,
                    style: context.texts.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      style: context.texts.bodyMedium?.copyWith(
                        color: p.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  if (timer)
                    Text(
                      l.digits(
                        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}',
                      ),
                      textDirection: TextDirection.ltr,
                      style: context.texts.titleLarge?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w700,
                        color: p.brandStrong,
                      ),
                    ),
                ],
              ),
            ),
            if (detail == null) ...[
              const SizedBox(width: AppSpacing.compact),
              if (reconnecting)
                const VerificationSpinner(size: 26, stroke: 3)
              else if (limited)
                Icon(Icons.timer_outlined, color: p.brandStrong, size: 30)
              else
                _badge(context),
            ],
          ],
        ),
      ),
    );
  }

  Widget _badge(BuildContext context) => ExcludeSemantics(
    child: SvgPicture.asset(
      'assets/branding/whatsapp.svg',
      height: 32,
      width: 32,
      colorFilter: ColorFilter.mode(context.palette.success, BlendMode.srcIn),
    ),
  );
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.action,
    required this.state,
    required this.index,
    required this.onAction,
  });
  final VerificationAction action;
  final VerificationState state;
  final int index;
  final ValueChanged<VerificationAction> onAction;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final cancel = action == VerificationAction.cancel;
    final plain =
        cancel &&
        (state.actions.length != 2 ||
            state.status == VerificationStatus.checking ||
            state.status == VerificationStatus.limited);
    final filled = !plain && index == 0;
    final label = context.l10n.verificationAction(action);
    final enabled = state.enabled(action);
    final loading =
        action == VerificationAction.checking || state.busy == action;
    final foreground = filled
        ? (enabled ? Colors.white : palette.brandStrong)
        : plain
        ? palette.textSecondary
        : palette.brandStrong;
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(
        Size.fromHeight(AppSizes.button),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: AppSpacing.compact,
          vertical: AppSpacing.compact,
        ),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
      backgroundColor: filled
          ? WidgetStatePropertyAll(
              enabled ? AppColors.brand600 : palette.brandSoftBorder,
            )
          : null,
      foregroundColor: WidgetStatePropertyAll(
        !enabled && !filled ? palette.textMuted : foreground,
      ),
      side: !filled && !plain
          ? WidgetStatePropertyAll(
              BorderSide(
                color: enabled ? palette.brand : palette.border,
                width: 1.5,
              ),
            )
          : null,
      animationDuration: AppMotion.of(context, AppMotion.press),
      textStyle: WidgetStatePropertyAll(
        context.texts.labelLarge?.copyWith(
          fontSize: AppTypography.title,
          fontWeight: plain ? FontWeight.w500 : FontWeight.w700,
          height: 1.4,
        ),
      ),
    );
    final callback = enabled ? () => onAction(action) : null;
    final text = Text(label, textAlign: TextAlign.center);
    final child = loading
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              VerificationSpinner(size: 19, color: foreground, stroke: 2.3),
              const SizedBox(width: AppSpacing.sm),
              Flexible(child: text),
            ],
          )
        : text;
    final key = ValueKey(action);
    if (plain) {
      return TextButton(
        key: key,
        style: style,
        onPressed: callback,
        child: child,
      );
    }
    if (filled) {
      return FilledButton(
        key: key,
        style: style,
        onPressed: callback,
        child: child,
      );
    }
    return OutlinedButton(
      key: key,
      style: style,
      onPressed: callback,
      child: child,
    );
  }
}
