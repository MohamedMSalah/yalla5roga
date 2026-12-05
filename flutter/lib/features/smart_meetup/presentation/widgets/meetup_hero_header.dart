import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class MeetupHeroHeader extends StatelessWidget {
  const MeetupHeroHeader({super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 104,
        width: double.infinity,
        child: CustomPaint(
          painter: _MeetupRoadArtwork(context.palette.brandStrong),
          child: Center(
            child: Transform.rotate(
              angle: .7853981634,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: AppPalette.actionGradient,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(30),
                    topRight: Radius.circular(30),
                    bottomLeft: Radius.circular(30),
                    bottomRight: Radius.circular(8),
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .25),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: context.palette.brand.withValues(alpha: .18),
                      blurRadius: 18,
                      offset: const Offset(5, 5),
                    ),
                  ],
                ),
                child: Transform.rotate(
                  angle: -.7853981634,
                  child: const Icon(
                    Icons.group_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        context.l10n.meetupHeroTitle,
        textAlign: TextAlign.center,
        style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 5),
      Text(
        context.l10n.meetupHeroSubtitle,
        textAlign: TextAlign.center,
        style: context.texts.bodyMedium?.copyWith(
          color: context.palette.textSecondary,
        ),
      ),
      const SizedBox(height: 20),
    ],
  );
}

class _MeetupRoadArtwork extends CustomPainter {
  const _MeetupRoadArtwork(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: .09)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < 4; i++) {
      final y = size.height * (.25 + i * .18);
      canvas.drawPath(
        Path()
          ..moveTo(size.width * .1, y)
          ..cubicTo(
            size.width * .36,
            y - 20,
            size.width * .66,
            y + 20,
            size.width * .9,
            y - 6,
          ),
        paint,
      );
    }
    for (final point in [
      Offset(size.width * .19, size.height * .64),
      Offset(size.width * .8, size.height * .32),
    ]) {
      canvas.drawLine(
        point,
        Offset(size.width / 2, size.height * .65),
        paint..color = color.withValues(alpha: .24),
      );
      canvas.drawCircle(
        point,
        10,
        Paint()..color = color.withValues(alpha: .08),
      );
      canvas.drawCircle(point, 4, Paint()..color = color.withValues(alpha: .7));
    }
  }

  @override
  bool shouldRepaint(_MeetupRoadArtwork oldDelegate) =>
      oldDelegate.color != color;
}
