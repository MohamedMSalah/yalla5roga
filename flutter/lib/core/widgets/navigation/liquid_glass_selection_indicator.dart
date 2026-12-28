import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

/// Glowing Cairo Nightlife active pill inside the floating bottom navigation bar.
class LiquidGlassSelectionIndicator extends StatelessWidget {
  const LiquidGlassSelectionIndicator({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final primary = context.colors.primary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Center(
        child: SizedBox(
          width: double.infinity,
          height: lerpDouble(42, 52, progress),
          child: Opacity(
            opacity: progress.clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                color: highContrast ? primary : null,
                gradient: highContrast ? null : AppPalette.navActiveGradient,
                border: highContrast
                    ? null
                    : Border.all(color: Colors.white.withValues(alpha: 0.28)),
                boxShadow: highContrast
                    ? null
                    : AppShadows.glow(
                        AppColors.vividMagenta,
                        alpha: 0.34 * progress,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
