import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

/// Colors for the illustrated Home surfaces, aligned to Bold Playful Social · Cairo Nightlife.
class HomeStyle {
  HomeStyle(BuildContext context) : dark = context.palette.isDark;

  final bool dark;

  static const gutter = 16.0;
  static const sectionGap = 25.0;
  static const headerGap = 12.0;
  static const sectionTitle = 20.0;
  static const sectionIcon = 20.0;
  static const sectionAction = 13.0;
  static const userName = 22.0;
  static const greeting = 13.0;
  static const heroTitle = 20.0;
  static const heroBody = 13.0;
  static const quickActionLabel = 13.0;
  static const quickActionIcon = 26.0;

  Color get text => dark ? Colors.white : AppColors.indigoInk;
  Color get muted => dark ? const Color(0xFFC8BEE5) : const Color(0xFF534674);
  Color get accent => dark ? AppColors.softLavender : AppColors.electricViolet;
  Color get border => dark ? AppColors.velvetBorder : AppColors.daylightBorder;
  Color get heroBorder =>
      dark ? Colors.white.withValues(alpha: 0.22) : const Color(0xFFD8C7FE);
  Color get heroGlow =>
      dark ? const Color(0x99EC4899) : const Color(0x66EC4899);
  Color get heroCurve =>
      dark ? const Color(0x55FF6B35) : const Color(0x44FF6B35);
  Color get statusFill =>
      dark ? const Color(0xFF0F352E) : const Color(0xFFDCFCE7);
  Color get avatarRing =>
      dark ? AppColors.vividMagenta : AppColors.electricViolet;

  LinearGradient get avatar => const LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [AppColors.electricViolet, AppColors.vividMagenta],
  );

  LinearGradient get hero => const LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [
      AppColors.electricViolet,
      AppColors.vividMagenta,
      AppColors.sunsetTangerine,
    ],
  );

  LinearGradient get panel => LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: dark
        ? const [AppColors.velvetMuted, AppColors.velvetSurface]
        : const [Colors.white, AppColors.daylightMuted],
  );
}
