import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class GroupPageColors {
  GroupPageColors(BuildContext context)
    : dark = Theme.of(context).brightness == Brightness.dark,
      text = context.palette.textPrimary,
      lightMuted = context.palette.textSecondary,
      lightAccent = context.palette.brandStrong,
      lightBorder = context.palette.brandSoftBorder;

  final bool dark;
  final Color text, lightMuted, lightAccent, lightBorder;

  Color get muted => dark ? const Color(0xFFBBA6D9) : lightMuted;
  Color get accent => dark ? const Color(0xFFCEA0FF) : lightAccent;
  Color get border => dark ? const Color(0xFF3C2D50) : lightBorder;
  Color get iconSurface =>
      dark ? const Color(0xFF251A35) : const Color(0xFFF0E6FB);
  List<Color> get card => dark
      ? const [Color(0xFF281C39), Color(0xFF20172D)]
      : const [Color(0xFFFCF8FF), Color(0xFFF3E9FC)];
}
