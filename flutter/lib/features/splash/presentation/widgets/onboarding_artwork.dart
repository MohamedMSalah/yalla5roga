import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'onboarding_content.dart';

/// Small, entirely local illustrations. The map is a schematic drawn in logical
/// pixels and the cards contain sample content.
class OnboardingArtwork extends StatefulWidget {
  const OnboardingArtwork({
    super.key,
    required this.slide,
    required this.active,
  });

  final OnboardingSlide slide;
  final bool active;

  @override
  State<OnboardingArtwork> createState() => _OnboardingArtworkState();
}

class _OnboardingArtworkState extends State<OnboardingArtwork>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
    value: 1,
  );

  void _syncMotion() {
    if (widget.active && !AppMotion.reduce(context)) {
      if (!_motion.isAnimating) _motion.repeat(reverse: true);
    } else {
      _motion.stop();
      _motion.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant OnboardingArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _syncMotion();
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  Widget _floating({
    required double left,
    required double top,
    required double tilt,
    required Widget child,
    double phase = 0,
  }) => Positioned(
    left: left,
    top: top,
    child: AnimatedBuilder(
      animation: _motion,
      child: RepaintBoundary(child: child),
      builder: (context, child) {
        final wave = math.sin(_motion.value * math.pi + phase);
        return Transform.translate(
          offset: Offset(0, wave * 6),
          child: Transform.rotate(angle: tilt + wave * 0.018, child: child),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final meetup = widget.slide == OnboardingSlide.meetup;
    final groups = widget.slide == OnboardingSlide.groups;
    final colors = context.palette;
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: 352,
        height: 242,
        child: RepaintBoundary(
          child: Stack(
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(36),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: Theme.of(context).brightness == Brightness.dark
                          ? AppPalette.darkSelectedGradient
                          : AppPalette.actionGradient,
                    ),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _ScenePainter(
                          drawMap: !groups,
                          routes: meetup,
                          motion: _motion,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (groups) ...[
                _floating(
                  left: 26,
                  top: 38,
                  tilt: -0.11,
                  child: _PreviewCard(
                    icon: Icons.groups_rounded,
                    title: l.onboardingWeekendCrew,
                    detail: const _Avatars(),
                  ),
                ),
                _floating(
                  left: 151,
                  top: 31,
                  tilt: 0.06,
                  child: _PreviewCard(
                    icon: Icons.event_rounded,
                    title: l.onboardingSaturdayOuting,
                  ),
                ),
                _floating(
                  left: 131,
                  top: 131,
                  tilt: 0.1,
                  phase: math.pi,
                  child: _PreviewCard(
                    icon: Icons.how_to_vote_rounded,
                    title: l.onboardingVoteWinner,
                    detail: Row(
                      children: [
                        SizedBox(
                          width: 61,
                          child: LinearProgressIndicator(
                            value: .78,
                            minHeight: 5,
                            borderRadius: BorderRadius.circular(5),
                            backgroundColor: colors.brandSoft,
                            color: colors.brand,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(l.digits('78%'), style: context.texts.labelSmall),
                      ],
                    ),
                  ),
                ),
              ] else if (meetup) ...[
                const Positioned(
                  left: 38,
                  top: 43,
                  child: _Marker(Icons.person_rounded),
                ),
                const Positioned(
                  left: 289,
                  top: 52,
                  child: _Marker(Icons.person_rounded),
                ),
                const Positioned(
                  left: 267,
                  top: 176,
                  child: _Marker(Icons.person_rounded),
                ),
                const Positioned(
                  left: 152,
                  top: 95,
                  child: _Marker(Icons.flag_rounded, destination: true),
                ),
                _floating(
                  left: 82,
                  top: 157,
                  tilt: -0.07,
                  child: _PreviewCard(
                    icon: Icons.near_me_rounded,
                    title: l.onboardingMeetHere,
                  ),
                ),
              ] else ...[
                _floating(
                  left: 239,
                  top: 36,
                  tilt: .12,
                  child: const _Marker(Icons.restaurant_rounded),
                ),
                _floating(
                  left: 57,
                  top: 40,
                  tilt: -.10,
                  phase: math.pi,
                  child: const _Marker(Icons.place_rounded, destination: true),
                ),
                const Positioned(
                  left: 263,
                  top: 147,
                  child: _Marker(Icons.park_rounded),
                ),
                _floating(
                  left: 46,
                  top: 115,
                  tilt: -.09,
                  child: _PreviewCard(
                    icon: Icons.local_cafe_rounded,
                    title: l.onboardingCoffeeGarden,
                    detail: Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: AppColors.amber700,
                          size: 17,
                        ),
                        const SizedBox(width: 4),
                        Text(l.digits('4.8'), style: context.texts.labelMedium),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.icon, required this.title, this.detail});

  final IconData icon;
  final String title;
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      constraints: const BoxConstraints(minWidth: 148, maxWidth: 188),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.brandSoftBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .22),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.brandSoft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: palette.brandStrong, size: 22),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (detail != null) ...[const SizedBox(height: 4), detail!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatars extends StatelessWidget {
  const _Avatars();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final color in const [
        AppColors.brand200,
        AppColors.amber100,
        AppColors.brand100,
      ])
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 3),
          child: CircleAvatar(
            radius: 9,
            backgroundColor: color,
            child: const Icon(
              Icons.person_rounded,
              size: 13,
              color: AppColors.brand700,
            ),
          ),
        ),
    ],
  );
}

class _Marker extends StatelessWidget {
  const _Marker(this.icon, {this.destination = false});

  final IconData icon;
  final bool destination;

  @override
  Widget build(BuildContext context) => Container(
    width: destination ? 48 : 34,
    height: destination ? 48 : 34,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: destination ? AppColors.amber100 : AppColors.brand100,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: Icon(icon, color: AppColors.brand700, size: destination ? 25 : 18),
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.drawMap,
    required this.routes,
    required this.motion,
  }) : super(repaint: routes ? motion : null);

  final bool drawMap;
  final bool routes;
  final Animation<double> motion;

  static final _roads = [
    Path()
      ..moveTo(-16, 179)
      ..cubicTo(90, 169, 145, 65, 375, 70),
    Path()
      ..moveTo(26, -10)
      ..cubicTo(107, 41, 94, 179, 183, 254),
    Path()
      ..moveTo(198, -16)
      ..cubicTo(215, 41, 164, 162, 360, 191),
    Path()
      ..moveTo(305, -3)
      ..cubicTo(271, 69, 278, 168, 225, 255),
    Path()
      ..moveTo(-20, 78)
      ..cubicTo(80, 77, 172, 157, 370, 143),
  ];
  static final _routeMetrics = [
    Path()
      ..moveTo(55, 60)
      ..quadraticBezierTo(110, 56, 176, 119),
    Path()
      ..moveTo(306, 69)
      ..quadraticBezierTo(215, 61, 176, 119),
    Path()
      ..moveTo(284, 193)
      ..quadraticBezierTo(201, 161, 176, 119),
  ].map((path) => path.computeMetrics().first).toList(growable: false);

  @override
  void paint(Canvas canvas, Size size) {
    final tint = Paint()..color = Colors.white.withValues(alpha: .08);
    canvas.drawCircle(const Offset(312, 9), 97, tint);
    canvas.drawCircle(const Offset(35, 237), 81, tint);
    tint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(const Offset(264, 107), 82, tint);
    canvas.drawCircle(const Offset(264, 107), 104, tint);
    if (!drawMap) {
      const gap = 20.0;
      tint.style = PaintingStyle.fill;
      for (double x = 14; x < size.width; x += gap) {
        for (double y = 15; y < size.height; y += gap) {
          canvas.drawCircle(Offset(x, y), 1.3, tint);
        }
      }
      return;
    }
    final road = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = Colors.white.withValues(alpha: .13);
    for (final path in _roads) {
      canvas.drawPath(path, road);
    }
    if (!routes) return;
    final route = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = AppColors.amber100;
    final fraction = .22 + .78 * Curves.easeInOut.transform(motion.value);
    for (final metric in _routeMetrics) {
      canvas.drawPath(metric.extractPath(0, metric.length * fraction), route);
    }
  }

  @override
  bool shouldRepaint(covariant _ScenePainter oldDelegate) =>
      drawMap != oldDelegate.drawMap ||
      routes != oldDelegate.routes ||
      motion != oldDelegate.motion;
}
