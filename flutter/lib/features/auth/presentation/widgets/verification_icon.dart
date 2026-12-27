import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../providers/verification_state.dart';

/// Shared stroke, view box and optical centre for the verification illustrations.
class VerificationIcon extends StatelessWidget {
  const VerificationIcon({
    super.key,
    required this.status,
    required this.label,
  });
  final VerificationStatus status;
  final String label;

  static const _rays = '<path d="M22 10l-3-5M32 7V2M42 10l3-5"/>';
  static const _shield =
      '<path d="M32 14Q23 21 11 23V34Q11 51 32 61Q53 51 53 34V23Q41 21 32 14Z"/>';
  static const _alert = '<path d="M32 29V39M32 46v.2"/>';
  static const _badge =
      '<circle cx="50" cy="48" r="11"/><path d="M50 43v5m0 5v.1"/>';
  static const _check = '<path d="m22 33 7 7 14-15"/>';
  static const _clock = '<path d="M35 56a21 21 0 1 1 17-22M31 23v13l6 4"/>';
  static const _refresh =
      '<path d="M9 25A24 24 0 0 1 53 21M53 10v12H41M55 39A24 24 0 0 1 11 43M11 54V42h12"/>';
  static const _cloud =
      '<path d="M18 54a12 12 0 0 1-2-24 16 16 0 0 1 31-1 13 13 0 0 1 0 25Z"/>';
  String get _paths => switch (status) {
    VerificationStatus.starting => '$_rays$_shield<path d="m24 36 6 6 10-12"/>',
    VerificationStatus.waiting =>
      '$_rays<path d="M16 17h32a9 9 0 0 1 9 9v16a9 9 0 0 1-9 9H26L10 60V46a9 9 0 0 1-3-7V26a9 9 0 0 1 9-9Z"/>$_check',
    VerificationStatus.success => '<circle cx="32" cy="32" r="26"/>$_check',
    VerificationStatus.expired ||
    VerificationStatus.timeout => '$_rays$_clock$_badge',
    VerificationStatus.offline =>
      '$_rays<path d="M5 27Q18 15 37 17M50 20l8 6M14 36q6-6 14-7M40 29l6 3M24 46l7-5M10 55l43-43"/>$_badge',
    VerificationStatus.reconnecting || VerificationStatus.closing => _refresh,
    VerificationStatus.limited =>
      '<path d="M26 5h12M32 5v8M48 19l5-5"/><circle cx="32" cy="36" r="23"/>$_alert',
    VerificationStatus.service ||
    VerificationStatus.internal => '$_rays$_cloud$_alert',
    VerificationStatus.cancelled =>
      '<circle cx="32" cy="32" r="26"/><path d="m23 23 18 18m0-18L23 41"/>',
    VerificationStatus.invalidPhone => '<rect x="16" y="5" width="32" height="54" rx="6"/><path d="M29 52h6M32 20v12m0 7v.1"/>',
    VerificationStatus.storage => '<rect x="11" y="25" width="42" height="32" rx="6"/><path d="M20 25v-7a12 12 0 0 1 24 0v7M32 38v7"/>',
    VerificationStatus.checking =>
      '$_rays$_shield<circle cx="32" cy="36" r="10"/><path d="M32 30v6l4 3"/>',
    _ => '$_rays$_shield$_alert',
  };
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final success = status == VerificationStatus.success;
    final color = success ? palette.success : palette.brandStrong;
    final bg = success
        ? palette.successSoft
        : palette.isDark
        ? palette.brandSoft
        : palette.brandSoftBorder;
    final whatsApp =
        status == VerificationStatus.sharing ||
        status == VerificationStatus.processingContact ||
        status == VerificationStatus.unavailable ||
        status == VerificationStatus.installFailed;
    final progress =
        status == VerificationStatus.checking ||
        status == VerificationStatus.processingContact;
    final reduce = AppMotion.reduce(context);
    final glyph = whatsApp
        ? Stack(
            clipBehavior: Clip.none,
            children: [
              SvgPicture.asset(
                'assets/branding/whatsapp.svg',
                width: 60,
                height: 60,
                colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
              ),
              if (status != VerificationStatus.sharing &&
                  status != VerificationStatus.processingContact)
                Positioned(
                  right: -6,
                  top: -5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: bg,
                    ),
                    child: Icon(
                      Icons.error_outline_rounded,
                      size: 28,
                      color: color,
                    ),
                  ),
                ),
            ],
          )
        : SvgPicture.string(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" fill="none" stroke="black" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round">$_paths</svg>',
            width: 64,
            height: 64,
            colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          );
    return Semantics(
      image: true,
      label: label,
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(status),
          duration: AppMotion.of(
            context,
            success ? AppMotion.emphasis : AppMotion.standard,
          ),
          curve: AppMotion.enter,
          tween: Tween(begin: reduce ? 1 : 0, end: 1),
          builder: (_, value, child) => Opacity(
            opacity: value,
            child: Transform.scale(
              scale: 1 - (success ? .22 : .07) * (1 - value),
              child: child,
            ),
          ),
          child: SizedBox.square(
            dimension: 120,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                  child: Center(child: glyph),
                ),
                if (progress)
                  VerificationSpinner(size: 120, color: color, stroke: 5),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class VerificationSpinner extends StatelessWidget {
  const VerificationSpinner({
    super.key,
    this.size = 36,
    this.color,
    this.stroke = 3.5,
  });
  final double size, stroke;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.palette.brand;
    return SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        value: AppMotion.reduce(context) ? .72 : null,
        strokeWidth: stroke,
        strokeCap: StrokeCap.round,
        color: ink,
        backgroundColor: ink.withValues(alpha: .16),
      ),
    );
  }
}
