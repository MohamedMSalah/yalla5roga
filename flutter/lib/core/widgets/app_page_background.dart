import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

/// Ambient Cairo Nightlife gradient backdrop for both dark twilight and airy daylight themes.
class AppPageBackground extends StatelessWidget {
  const AppPageBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.palette.isDark;
    final background = dark ? AppColors.twilight950 : AppColors.daylightBg;
    final upperBackground = dark
        ? AppColors.twilight900
        : AppColors.daylightUpper;
    final violetGlow = dark ? const Color(0x667C3AED) : const Color(0x55C4B5FD);
    final coralGlow = dark ? const Color(0x38EC4899) : const Color(0x2EFF9E7D);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [upperBackground, background, background],
          stops: const [0, .52, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          PositionedDirectional(
            top: -20,
            start: -40,
            end: 60,
            height: 290,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const AlignmentDirectional(-.25, -.4),
                    radius: .85,
                    colors: [violetGlow, violetGlow.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            top: -10,
            start: 100,
            end: -40,
            height: 250,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const AlignmentDirectional(.6, -.35),
                    radius: .75,
                    colors: [coralGlow, coralGlow.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
