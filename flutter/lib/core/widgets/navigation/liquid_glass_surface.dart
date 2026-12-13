import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

/// A clipped, frosted surface for controls that float over page content.
class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.borderRadius,
    this.blurEnabled = true,
    required this.child,
  });

  final BorderRadius borderRadius;
  final bool blurEnabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final highContrast = MediaQuery.highContrastOf(context);
    final useBlur = blurEnabled && !highContrast;
    // The app interpolates these palette colors when its theme changes. Use
    // the interpolated luminance for opacity and blur as well.
    final darkness = 1 - palette.navBackground.computeLuminance();
    final reflection = AppPalette.light.surface;
    final base = Color.lerp(
      palette.navBackground,
      context.colors.shadow,
      .20 * darkness,
    )!;
    final opacity = .73 + .07 * darkness;
    final sigma = 15 + 3 * darkness;
    final tint = DecoratedBox(
      decoration: BoxDecoration(
        color: highContrast ? palette.navBackground.withValues(alpha: 1) : null,
        gradient: highContrast
            ? null
            : LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [
                  Color.lerp(
                    base,
                    reflection,
                    .12 * darkness,
                  )!.withValues(alpha: opacity),
                  base.withValues(alpha: opacity - .06),
                ],
              ),
      ),
      child: const SizedBox.expand(),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: highContrast ? null : AppShadows.floating(palette.shadow),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(
              width: highContrast ? 1.5 : 1,
              color: highContrast
                  ? palette.textSecondary
                  : reflection.withValues(alpha: .85 - .67 * darkness),
            ),
          ),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: useBlur
                      ? BackdropFilter(
                          filter: ui.ImageFilter.blur(
                            sigmaX: sigma,
                            sigmaY: sigma,
                          ),
                          child: tint,
                        )
                      : tint,
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
