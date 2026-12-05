import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class CairoSkylineHeader extends StatelessWidget {
  const CairoSkylineHeader({super.key, required this.child});

  static const double skylineHeight = 91;

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      PositionedDirectional(
        bottom: 0,
        start: 0,
        end: 0,
        height: skylineHeight,
        child: IgnorePointer(
          child: SvgPicture.asset(
            'assets/home/cairo_skyline.svg',
            fit: BoxFit.fitHeight,
            alignment: AlignmentDirectional.bottomEnd,
            matchTextDirection: true,
            excludeFromSemantics: true,
          ),
        ),
      ),
      child,
    ],
  );
}
