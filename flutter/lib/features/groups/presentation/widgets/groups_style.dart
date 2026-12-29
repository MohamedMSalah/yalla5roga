import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class GroupsPageBackground extends StatelessWidget {
  const GroupsPageBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.palette.isDark;
    return DecoratedBox(
      decoration: BoxDecoration(color: context.palette.background),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const AlignmentDirectional(.47, -.81),
            radius: .85,
            colors: dark
                ? const [Color(0x557C3AED), Color(0x000B0917)]
                : const [Color(0x55C4B5FD), Color(0x00F7F5FF)],
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const AlignmentDirectional(-.55, -.52),
              radius: .72,
              colors: dark
                  ? const [Color(0x30EC4899), Color(0x000B0917)]
                  : const [Color(0x28FF9E7D), Color(0x00F7F5FF)],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

abstract final class GroupsStyle {
  static const cardHeight = 92.0;
  static const cardVerticalPadding = 12.0;
  static const imageSize = 58.0;
  static const cardRadius = 22.0;
  static const actionRadius = 26.0;
  static const gap = 12.0;

  static BoxDecoration panel(AppPalette palette, double radius) =>
      BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: palette.isDark
              ? Colors.white.withValues(alpha: 0.12)
              : palette.border,
        ),
        gradient: palette.isDark
            ? const LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [Color(0xFF1F193B), Color(0xFF16112B)],
              )
            : LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [palette.surface, AppColors.daylightMuted],
              ),
      );

  static const action = AppPalette.actionGradient;
  static const selected = AppPalette.selectedGradient;
  static const banner = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [
      AppColors.electricViolet,
      AppColors.vividMagenta,
      AppColors.sunsetCoral,
    ],
  );

  static const shine = RadialGradient(
    center: AlignmentDirectional(-.96, -1.45),
    radius: 1.55,
    colors: [Color(0x48FFFFFF), Color(0x00FFFFFF)],
  );

  static const actionGlow = BoxShadow(
    color: Color(0x48EC4899),
    blurRadius: 16,
    spreadRadius: -4,
    offset: Offset(0, 4),
  );

  static TextStyle text(
    BuildContext context,
    double size,
    Color color, {
    FontWeight weight = FontWeight.w400,
    double height = 1.22,
  }) => (context.texts.bodyMedium ?? const TextStyle()).copyWith(
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height,
    letterSpacing: 0,
  );
}
