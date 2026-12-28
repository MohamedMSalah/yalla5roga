import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/group_page_colors.dart';

class GroupPageBackground extends StatelessWidget {
  const GroupPageBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = GroupPageColors(context).dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-.55, -.9),
          radius: 1.15,
          colors: dark
              ? const [
                  Color(0xFF28194D),
                  AppColors.twilight900,
                  AppColors.twilight950,
                ]
              : const [
                  Color(0xFFECE2FF),
                  AppColors.daylightUpper,
                  AppColors.daylightBg,
                ],
          stops: const [0, .45, 1],
        ),
      ),
      child: child,
    );
  }
}
