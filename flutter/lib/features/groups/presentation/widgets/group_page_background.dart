import 'package:flutter/material.dart';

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
          radius: 1.1,
          colors: dark
              ? const [Color(0xFF291941), Color(0xFF191226), Color(0xFF100D17)]
              : const [Color(0xFFECDBFB), Color(0xFFF5EDFC), Color(0xFFFAF7FD)],
          stops: const [0, .45, 1],
        ),
      ),
      child: child,
    );
  }
}
