import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class GroupPageColors {
  GroupPageColors(BuildContext context)
    : palette = context.palette,
      dark = context.palette.isDark;

  final AppPalette palette;
  final bool dark;

  Color get text => palette.textPrimary;
  Color get muted => palette.textSecondary;
  Color get accent => palette.brandStrong;
  Color get border => palette.border;
  Color get iconSurface => palette.brandSoft;
  List<Color> get card => dark
      ? const [AppColors.velvetMuted, AppColors.velvetSurface]
      : const [Colors.white, AppColors.daylightMuted];
}
