import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';

class AppColors {
  const AppColors._();

  // Violet brand scale shared by both themes.
  static const brand50 = Color(0xFFF5F3FF);
  static const brand100 = Color(0xFFEDE9FE);
  static const brand200 = Color(0xFFDDD6FE);
  static const brand500 = Color(0xFF8B5CF6);
  static const brand600 = Color(0xFF7C3AED);
  static const brand700 = Color(0xFF6D28D9);

  // Cairo Nightlife signature brand & sunset accents.
  static const electricViolet = Color(0xFF7C3AED);
  static const vividViolet = Color(0xFF8B5CF6);
  static const softLavender = Color(0xFFC4B5FD);
  static const vividMagenta = Color(0xFFEC4899);
  static const sunsetCoral = Color(0xFFFF6B4A);
  static const sunsetTangerine = Color(0xFFFF6B35);

  // Semantic accents.
  static const emeraldMint = Color(0xFF22D3A6);
  static const emeraldDeep = Color(0xFF059669);
  static const skyTeal = Color(0xFF38BDF8);
  static const cobaltBlue = Color(0xFF3B82F6);
  static const warmGold = Color(0xFFFBBF24);

  // Dark canvas & translucent velvet-plum glass tokens (Cairo Nightlife v2).
  static const twilight950 = Color(0xFF0B0917);
  static const twilight900 = Color(0xFF15102E);
  static const velvetSurface = Color(0xFF19142F);
  static const velvetMuted = Color(0xFF231C3F);
  static const velvetSoft = Color(0xFF2D2350);
  static const velvetBorder = Color(0xFF342958);
  static const navDockDark = Color(0xFF1A1430);
  static const inputFillDark = Color(0xFF16112B);

  // Light canvas & daylight lavender tokens.
  static const daylightBg = Color(0xFFF7F5FF);
  static const daylightUpper = Color(0xFFF0E9FF);
  static const daylightMuted = Color(0xFFF2EEFD);
  static const daylightSoft = Color(0xFFE7DFFC);
  static const daylightBorder = Color(0xFFE2D8F8);
  static const indigoInk = Color(0xFF140E29);

  // Neutral scale for legacy explicit color consumers.
  static const slate50 = Color(0xFFF8FAFC);
  static const slate100 = Color(0xFFF1F5F9);
  static const slate200 = Color(0xFFE2E8F0);
  static const slate300 = Color(0xFFCBD5E1);
  static const slate400 = Color(0xFF94A3B8);
  static const slate500 = Color(0xFF64748B);
  static const slate600 = Color(0xFF475569);
  static const slate700 = Color(0xFF334155);
  static const slate800 = Color(0xFF1E293B);
  static const slate900 = Color(0xFF0F172A);
  static const slate950 = Color(0xFF020617);

  static const amber50 = Color(0xFFFFFBEB);
  static const amber100 = Color(0xFFFEF3C7);
  static const amber700 = Color(0xFFB45309);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald400 = Color(0xFF34D399);
  static const emerald500 = Color(0xFF10B981);
  static const rose50 = Color(0xFFFFF1F2);
  static const rose500 = Color(0xFFF43F5E);
  static const rose600 = Color(0xFFE11D48);
  static const violet500 = Color(0xFF8B5CF6);

  static AppPalette of(BuildContext context) {
    return Theme.of(context).extension<AppPalette>() ?? AppPalette.light;
  }
}
