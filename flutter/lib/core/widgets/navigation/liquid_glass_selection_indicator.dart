import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

/// Reflective tint above an existing glass surface. It shares the host blur.
class LiquidGlassSelectionIndicator extends StatelessWidget {
  const LiquidGlassSelectionIndicator({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final palette = context.palette;
    final primary = context.colors.primary;
    final highlight = Color.lerp(palette.surface, primary, .25)!;
    final edge = Color.lerp(primary, AppPalette.light.surface, .40)!;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Center(
        child: SizedBox(
          width: double.infinity,
          height: lerpDouble(42, 52, progress),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              color: highContrast ? primary.withValues(alpha: progress) : null,
              gradient: highContrast
                  ? null
                  : LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: [
                        highlight.withValues(alpha: .62 * progress),
                        primary.withValues(alpha: .13 * progress),
                      ],
                    ),
              border: highContrast
                  ? null
                  : Border.all(color: edge.withValues(alpha: .30 * progress)),
            ),
          ),
        ),
      ),
    );
  }
}
