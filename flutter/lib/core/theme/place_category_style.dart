import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/places/outing_vibe.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';

/// Consistent icon + vibrant Cairo Nightlife colors for place categories (vibes).
extension PlaceCategoryStyle on OutingVibe {
  IconData get icon => switch (this) {
    OutingVibe.food => Icons.restaurant_rounded,
    OutingVibe.activity => Icons.sports_esports_rounded,
    OutingVibe.outdoor => Icons.park_rounded,
    OutingVibe.movie => Icons.movie_rounded,
  };

  Color get softBackground => switch (this) {
    OutingVibe.food => const Color(0xFFFFEDE5),
    OutingVibe.activity => const Color(0xFFE0ECFF),
    OutingVibe.outdoor => const Color(0xFFDCFCE7),
    OutingVibe.movie => const Color(0xFFF3E8FF),
  };

  Color get darkSoftBackground => switch (this) {
    OutingVibe.food => const Color(0xFF3D2218),
    OutingVibe.activity => const Color(0xFF172C52),
    OutingVibe.outdoor => const Color(0xFF0F352E),
    OutingVibe.movie => const Color(0xFF311B4D),
  };

  Color get accent => switch (this) {
    OutingVibe.food => AppColors.sunsetTangerine,
    OutingVibe.activity => AppColors.cobaltBlue,
    OutingVibe.outdoor => AppColors.emeraldDeep,
    OutingVibe.movie => AppColors.electricViolet,
  };

  Color get darkAccent => switch (this) {
    OutingVibe.food => const Color(0xFFFF9B73),
    OutingVibe.activity => const Color(0xFF7CB4FF),
    OutingVibe.outdoor => AppColors.emeraldMint,
    OutingVibe.movie => AppColors.softLavender,
  };
}

/// Shared fallback when category is unknown.
abstract final class PlaceCategoryDefaults {
  static const IconData icon = Icons.place_rounded;
  static const Color softBackground = AppColors.brand100;
  static const Color accent = AppColors.electricViolet;
}
