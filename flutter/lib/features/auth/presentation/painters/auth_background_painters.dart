import 'package:flutter/material.dart';

class AuthMapPattern extends CustomPainter {
  const AuthMapPattern(this.color);

  final Color color;

  // Drawn in a 400 × 230 coordinate space, with two road widths and a
  // north-to-south fade. Some streets continue past the painted bounds.
  static final _arteries = Path()
    ..moveTo(-24, 127)
    ..cubicTo(15, 90, 43, 62, 96, 38)
    ..quadraticBezierTo(143, 14, 166, -16)
    ..moveTo(-16, 30)
    ..cubicTo(26, 72, 58, 43, 111, -12)
    ..moveTo(13, -10)
    ..cubicTo(43, 35, 85, 59, 121, 100)
    ..quadraticBezierTo(162, 153, 235, 183)
    ..moveTo(77, -12)
    ..quadraticBezierTo(113, 26, 156, 53)
    ..cubicTo(209, 81, 260, 87, 288, 121)
    ..quadraticBezierTo(309, 148, 340, 183)
    ..moveTo(182, -12)
    ..cubicTo(207, 18, 246, 21, 286, 48)
    ..quadraticBezierTo(335, 78, 421, 144)
    ..moveTo(284, -15)
    ..quadraticBezierTo(322, 17, 357, 41)
    ..quadraticBezierTo(388, 62, 416, 87)
    ..moveTo(37, 180)
    ..cubicTo(79, 129, 110, 125, 151, 94)
    ..quadraticBezierTo(200, 50, 244, -12)
    ..moveTo(158, 192)
    ..cubicTo(215, 140, 248, 121, 283, 95)
    ..quadraticBezierTo(330, 65, 388, -15)
    ..moveTo(267, 195)
    ..quadraticBezierTo(307, 164, 337, 132)
    ..quadraticBezierTo(377, 86, 421, 56);

  static final _streets = Path()
    ..moveTo(-13, 61)
    ..lineTo(28, 100)
    ..quadraticBezierTo(47, 116, 68, 152)
    ..lineTo(82, 181)
    ..moveTo(-6, 152)
    ..quadraticBezierTo(19, 126, 46, 110)
    ..lineTo(86, 88)
    ..quadraticBezierTo(122, 70, 146, 45)
    ..moveTo(1, 80)
    ..lineTo(24, 66)
    ..moveTo(54, 19)
    ..lineTo(90, -9)
    ..moveTo(46, 56)
    ..quadraticBezierTo(69, 77, 90, 103)
    ..lineTo(126, 143)
    ..lineTo(151, 159)
    ..moveTo(79, 46)
    ..lineTo(98, 65)
    ..moveTo(106, 34)
    ..lineTo(143, 17)
    ..lineTo(175, 5)
    ..lineTo(198, 12)
    ..moveTo(110, 81)
    ..lineTo(133, 119)
    ..quadraticBezierTo(152, 146, 181, 168)
    ..moveTo(147, 54)
    ..lineTo(173, 81)
    ..lineTo(204, 103)
    ..lineTo(239, 144)
    ..quadraticBezierTo(266, 174, 291, 182)
    ..moveTo(167, 62)
    ..lineTo(189, 30)
    ..lineTo(219, -10)
    ..moveTo(180, 71)
    ..quadraticBezierTo(212, 45, 239, 39)
    ..lineTo(266, 35)
    ..moveTo(206, 17)
    ..quadraticBezierTo(234, 28, 257, 53)
    ..lineTo(284, 83)
    ..moveTo(274, -9)
    ..lineTo(268, 13)
    ..lineTo(225, 71)
    ..moveTo(307, 9)
    ..lineTo(290, 28)
    ..lineTo(277, 42)
    ..moveTo(288, 49)
    ..lineTo(276, 68)
    ..lineTo(254, 83)
    ..moveTo(321, 19)
    ..lineTo(339, -12)
    ..moveTo(311, 60)
    ..lineTo(297, 76)
    ..lineTo(275, 87)
    ..moveTo(333, 66)
    ..lineTo(362, 92)
    ..lineTo(391, 118)
    ..moveTo(358, 42)
    ..lineTo(380, 13)
    ..moveTo(378, 58)
    ..lineTo(392, 41)
    ..lineTo(409, 34)
    ..moveTo(315, 113)
    ..lineTo(340, 93)
    ..lineTo(349, 77)
    ..moveTo(235, 118)
    ..lineTo(216, 95)
    ..lineTo(195, 86)
    ..moveTo(58, 159)
    ..lineTo(85, 176)
    ..lineTo(108, 185);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const map = Rect.fromLTWH(0, 0, 400, 230);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(size.width / map.width, size.height / map.height);
    final road = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    road
      ..strokeWidth = 3.1
      ..shader = _fade(map, .77);
    canvas.drawPath(_arteries, road);
    road
      ..strokeWidth = 1.55
      ..shader = _fade(map, .52);
    canvas
      ..drawPath(_streets, road)
      ..restore();
  }

  Shader _fade(Rect rect, double alpha) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      color.withValues(alpha: alpha),
      color.withValues(alpha: 0),
    ],
    stops: const [.20, .84],
  ).createShader(rect);

  @override
  bool shouldRepaint(AuthMapPattern oldDelegate) => color != oldDelegate.color;
}

class AuthSkyline extends CustomPainter {
  const AuthSkyline(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const buildings = <(double, double, double, double)>[
      (0, 68, 12, 6),
      (10, 60, 11, 14),
      (20, 66, 9, 0),
      (28, 55, 12, 7),
      (38, 65, 12, 0),
      (48, 72, 9, 0),
      (65, 61, 11, 5),
      (75, 65, 13, 8),
      (86, 73, 9, 0),
      (98, 68, 17, 4),
      (111, 77, 13, 0),
      (135, 80, 16, 0),
      (151, 78, 15, 4),
      (229, 80, 16, 4),
      (245, 77, 15, 0),
      (270, 78, 12, 0),
      (279, 71, 14, 4),
      (296, 67, 14, 0),
      (310, 62, 13, 4),
      (322, 66, 10, 0),
      (332, 52, 13, 4),
      (346, 62, 13, 4),
      (356, 59, 12, 10),
      (369, 60, 12, 0),
      (379, 54, 12, 4),
      (391, 66, 10, 0),
    ];
    canvas
      ..save()
      ..scale(size.width / 400, size.height / 100);
    final paint = Paint()..color = color;
    for (final (x, y, width, roof) in buildings) {
      canvas.drawRect(Rect.fromLTRB(x, y, x + width, 100), paint);
      if (roof > 0) {
        canvas.drawRect(Rect.fromLTWH(x + 2, y - roof, width - 4, roof), paint);
      }
    }
    final tower = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(54, 97)
      ..lineTo(58, 34)
      ..lineTo(56, 31)
      ..lineTo(56, 26)
      ..lineTo(60, 21)
      ..lineTo(61, 5)
      ..lineTo(62.5, 21)
      ..lineTo(67, 26)
      ..lineTo(67, 31)
      ..lineTo(65, 34)
      ..lineTo(69, 97)
      ..close();
    for (var y = 39.0; y < 70; y += 6) {
      tower
        ..moveTo(61.5, y)
        ..lineTo(63.5, y + 2)
        ..lineTo(61.5, y + 4)
        ..lineTo(59.5, y + 2)
        ..close();
    }
    canvas.drawPath(tower, paint);
    _mosque(canvas, paint, 102, 65);
    _mosque(canvas, paint, 301, 66);
    _palm(canvas, paint, 18, 58);
    _palm(canvas, paint, 384, 61);
    canvas.restore();
  }

  void _mosque(Canvas canvas, Paint paint, double x, double y) {
    canvas.drawPath(
      Path()
        ..moveTo(x - 11, 100)
        ..lineTo(x - 11, y + 5)
        ..lineTo(x - 8, y + 5)
        ..cubicTo(x - 8, y - 1, x - 2, y - 2, x, y - 7)
        ..cubicTo(x + 2, y - 2, x + 8, y - 1, x + 8, y + 5)
        ..lineTo(x + 11, y + 5)
        ..lineTo(x + 11, 100)
        ..close()
        ..moveTo(x + 14, 100)
        ..lineTo(x + 14, y - 7)
        ..lineTo(x + 12, y - 7)
        ..lineTo(x + 12, y - 10)
        ..lineTo(x + 14, y - 10)
        ..quadraticBezierTo(x + 13, y - 15, x + 16, y - 20)
        ..quadraticBezierTo(x + 19, y - 15, x + 18, y - 10)
        ..lineTo(x + 20, y - 10)
        ..lineTo(x + 20, y - 7)
        ..lineTo(x + 18, y - 7)
        ..lineTo(x + 18, 100)
        ..close(),
      paint,
    );
  }

  void _palm(Canvas canvas, Paint paint, double x, double y) {
    canvas.drawPath(
      Path()
        ..moveTo(x + 1, y + 29)
        ..quadraticBezierTo(x + 3, y + 14, x, y)
        ..quadraticBezierTo(x - 5, y - 2, x - 9, y + 3)
        ..quadraticBezierTo(x - 8, y - 5, x - 1, y - 2)
        ..quadraticBezierTo(x - 8, y - 9, x - 10, y - 5)
        ..quadraticBezierTo(x - 5, y - 11, x, y - 4)
        ..quadraticBezierTo(x - 1, y - 10, x + 3, y - 11)
        ..quadraticBezierTo(x + 1, y - 8, x + 2, y - 4)
        ..quadraticBezierTo(x + 7, y - 11, x + 11, y - 6)
        ..quadraticBezierTo(x + 6, y - 7, x + 3, y - 2)
        ..quadraticBezierTo(x + 9, y - 5, x + 12, y + 2)
        ..quadraticBezierTo(x + 7, y - 2, x + 2, y)
        ..quadraticBezierTo(x + 5, y + 14, x + 4, y + 29)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(AuthSkyline oldDelegate) => color != oldDelegate.color;
}

class AuthHeaderCurve extends CustomPainter {
  const AuthHeaderCurve(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Size(:width, :height) = size;
    final path = Path()
      ..moveTo(0, height * .53)
      ..cubicTo(
        width * .20,
        -height * .61,
        width * .30,
        height * .93,
        width * .52,
        height * .82,
      )
      ..cubicTo(
        width * .73,
        height * .73,
        width * .86,
        -height * .39,
        width,
        height * .42,
      )
      ..lineTo(width, height)
      ..lineTo(0, height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(AuthHeaderCurve oldDelegate) => color != oldDelegate.color;
}

class AuthBottomWaves extends CustomPainter {
  const AuthBottomWaves(this.left, this.right);

  final Color left;
  final Color right;

  @override
  void paint(Canvas canvas, Size size) {
    final Size(:width, :height) = size;
    final front = Path()
      ..moveTo(0, height * .09)
      ..cubicTo(
        width * .21,
        -height * .37,
        width * .39,
        height * .91,
        width * .62,
        height * .69,
      )
      ..cubicTo(
        width * .80,
        height * .53,
        width * .87,
        height * .02,
        width,
        height * .55,
      )
      ..lineTo(width, height)
      ..lineTo(0, height)
      ..close();
    final back = Path()
      ..moveTo(0, height * .57)
      ..cubicTo(
        width * .25,
        -height * .08,
        width * .34,
        height * .87,
        width * .53,
        height * .71,
      )
      ..cubicTo(
        width * .70,
        height * .59,
        width * .85,
        -height * .25,
        width,
        height * .12,
      )
      ..lineTo(width, height)
      ..lineTo(0, height)
      ..close();
    canvas
      ..drawPath(back, Paint()..color = right)
      ..drawPath(front, Paint()..color = left);
  }

  @override
  bool shouldRepaint(AuthBottomWaves oldDelegate) =>
      left != oldDelegate.left || right != oldDelegate.right;
}
