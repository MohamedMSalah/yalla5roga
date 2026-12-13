import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../painters/auth_background_painters.dart';

class AuthBackground extends StatelessWidget {
  const AuthBackground({
    super.key,
    required this.headerHeight,
    required this.waveHeight,
  });

  final double headerHeight;
  final double waveHeight;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final sky = Color.lerp(palette.brandSoft, palette.brandSoftBorder, .30)!;
    final mapColor = Color.lerp(
      palette.surface,
      palette.brandSoftBorder,
      .95 - .89 * palette.background.computeLuminance(),
    )!;
    final skylineColor = Color.lerp(
      palette.brandSoftBorder,
      palette.brandStrong,
      .12,
    )!;
    final leftWave = Color.lerp(
      palette.brandSoftBorder,
      palette.brandStrong,
      .14,
    )!;
    final rightWave = Color.lerp(
      palette.brandSoft,
      palette.brandSoftBorder,
      .55,
    )!;

    return IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: palette.background),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: headerHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -.22),
                    radius: 1.06,
                    colors: [
                      Color.lerp(sky, palette.surface, .27)!,
                      Color.lerp(palette.brandSoft, palette.background, .28)!,
                      palette.background,
                    ],
                    stops: const [0, .64, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: headerHeight,
              child: RepaintBoundary(
                child: CustomPaint(painter: AuthMapPattern(mapColor)),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: headerHeight * .62,
              height: headerHeight * .38,
              child: RepaintBoundary(
                child: CustomPaint(painter: AuthSkyline(skylineColor)),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: headerHeight - 27,
              height: 29,
              child: CustomPaint(painter: AuthHeaderCurve(palette.background)),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: waveHeight,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: AuthBottomWaves(
                    leftWave.withValues(alpha: .79),
                    rightWave.withValues(alpha: .91),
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
