import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class OutingsStyle {
  OutingsStyle(BuildContext context)
    : dark = context.palette.isDark,
      highContrast = MediaQuery.highContrastOf(context),
      scheme = Theme.of(context).colorScheme;

  final bool dark;
  final bool highContrast;
  final ColorScheme scheme;

  static const gutter = 14.0;
  static const cardRadius = AppRadii.card;

  Color get text => highContrast
      ? scheme.onSurface
      : dark
      ? Colors.white
      : AppColors.indigoInk;
  Color get muted => highContrast
      ? scheme.onSurface
      : dark
      ? const Color(0xFFC8BEE5)
      : const Color(0xFF534674);
  Color get accent => highContrast
      ? scheme.onSurface
      : dark
      ? AppColors.softLavender
      : AppColors.electricViolet;
  Color get border => highContrast
      ? scheme.outline
      : dark
      ? AppColors.velvetBorder
      : AppColors.daylightBorder;
  Color get pill => highContrast
      ? scheme.surface
      : dark
      ? const Color(0xFF2E2452)
      : const Color(0xFFF0E9FF);
  Color get deadlineFill => highContrast
      ? scheme.surface
      : dark
      ? const Color(0xFF451D36)
      : const Color(0xFFFCE7F3);
  Color get deadlineText => highContrast
      ? scheme.onSurface
      : dark
      ? const Color(0xFFF9A8D4)
      : const Color(0xFFBE185D);

  static const primaryGradient = LinearGradient(
    begin: AlignmentDirectional.centerStart,
    end: AlignmentDirectional.centerEnd,
    colors: [
      AppColors.electricViolet,
      AppColors.vividMagenta,
      AppColors.sunsetTangerine,
    ],
  );

  static const progressGradient = LinearGradient(
    begin: AlignmentDirectional.centerStart,
    end: AlignmentDirectional.centerEnd,
    colors: [AppColors.vividMagenta, AppColors.sunsetCoral],
  );

  BoxDecoration panel({
    double radius = cardRadius,
    bool raised = false,
    bool date = false,
  }) => BoxDecoration(
    color: highContrast ? scheme.surface : null,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: date && dark ? Colors.white24 : border),
    gradient: highContrast
        ? null
        : LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: date
                ? (dark
                      ? const [AppColors.electricViolet, AppColors.vividMagenta]
                      : const [Color(0xFF8B5CF6), Color(0xFFEC4899)])
                : raised
                ? (dark
                      ? const [AppColors.velvetSoft, AppColors.velvetMuted]
                      : const [Color(0xFFFBF9FF), Color(0xFFF0E9FF)])
                : (dark
                      ? const [AppColors.velvetMuted, AppColors.velvetSurface]
                      : const [Colors.white, AppColors.daylightMuted]),
          ),
  );

  TextStyle label(
    BuildContext context,
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w500,
  }) => (context.texts.bodyMedium ?? const TextStyle()).copyWith(
    color: color ?? text,
    fontSize: size,
    fontWeight: weight,
    height: 1.2,
  );
}
