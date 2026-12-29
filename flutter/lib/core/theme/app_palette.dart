import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';

/// Semantic surface and content colors for the Bold Playful Social · Cairo Nightlife system.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.surfaceSoft,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.hint,
    required this.brand,
    required this.brandStrong,
    required this.brandSoft,
    required this.brandSoftBorder,
    required this.navBackground,
    required this.chipActive,
    required this.chipActiveText,
    required this.shadow,
    required this.inputFill,
  });

  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color surfaceSoft;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color hint;
  final Color brand;
  final Color brandStrong;
  final Color brandSoft;
  final Color brandSoftBorder;
  final Color navBackground;
  final Color chipActive;
  final Color chipActiveText;
  final Color shadow;
  final Color inputFill;

  /// Light palette: energetic violet & sunset accents on airy daylight lavender.
  static const light = AppPalette(
    background: AppColors.daylightBg,
    surface: Colors.white,
    surfaceMuted: AppColors.daylightMuted,
    surfaceSoft: AppColors.daylightSoft,
    border: AppColors.daylightBorder,
    textPrimary: AppColors.indigoInk,
    textSecondary: Color(0xFF534674),
    textMuted: Color(0xFF6F628F),
    hint: Color(0xFF6F628F),
    brand: AppColors.electricViolet,
    brandStrong: AppColors.brand700,
    brandSoft: Color(0xFFF3EEFF),
    brandSoftBorder: Color(0xFFD8C7FE),
    navBackground: Color(0xF7FFFFFF),
    chipActive: AppColors.electricViolet,
    chipActiveText: Colors.white,
    shadow: Color(0x14140E29),
    inputFill: Colors.white,
  );

  /// Dark palette: Cairo Nightlife twilight indigo with velvet-plum glass cards.
  static const dark = AppPalette(
    background: AppColors.twilight950,
    surface: AppColors.velvetSurface,
    surfaceMuted: AppColors.velvetMuted,
    surfaceSoft: AppColors.velvetSoft,
    border: AppColors.velvetBorder,
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFC8BEE5),
    textMuted: Color(0xFF9D92C2),
    hint: Color(0xFF9D92C2),
    brand: AppColors.vividViolet,
    brandStrong: AppColors.softLavender,
    brandSoft: Color(0xFF2A1F4D),
    brandSoftBorder: Color(0xFF5B3BA8),
    navBackground: AppColors.navDockDark,
    chipActive: AppColors.vividViolet,
    chipActiveText: Color(0xFFFFFFFF),
    shadow: Color(0x66000000),
    inputFill: AppColors.inputFillDark,
  );

  /// Map-first screens align cleanly with the twilight Cairo Nightlife canvas.
  static final discoverDark = dark.copyWith(
    background: AppColors.twilight950,
    surface: const Color(0xFF141029),
    surfaceMuted: AppColors.velvetSurface,
    border: AppColors.velvetBorder,
    textPrimary: Colors.white,
    textSecondary: const Color(0xFFC8BEE5),
    hint: const Color(0xFF9D92C2),
    brandSoftBorder: const Color(0xFF5B3BA8),
    inputFill: const Color(0xFF141029),
    navBackground: AppColors.navDockDark,
  );

  static ThemeData discoverTheme(ThemeData theme) =>
      theme.brightness == Brightness.light
      ? theme
      : theme.copyWith(
          extensions: [
            ...theme.extensions.values.where((value) => value is! AppPalette),
            discoverDark,
          ],
        );

  static const selectionHighlight = Color(0xFFA855F7);
  static const gradientText = Color(0xFFFFFFFF);

  /// Primary CTA gradient: Electric Violet → Vivid Magenta-Pink (matches reference mockups).
  static const actionGradient = LinearGradient(
    begin: AlignmentDirectional.centerStart,
    end: AlignmentDirectional.centerEnd,
    colors: [AppColors.electricViolet, AppColors.vividMagenta],
  );

  /// Hero banner & celebratory surface gradient tied to the Cairo sunset logo.
  static const sunsetGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [
      AppColors.electricViolet,
      AppColors.vividMagenta,
      AppColors.sunsetTangerine,
    ],
  );

  /// Teal-cyan glow gradient for Smart Meet CTA and hours tiles.
  static const tealGlowGradient = LinearGradient(
    begin: AlignmentDirectional.centerStart,
    end: AlignmentDirectional.centerEnd,
    colors: [Color(0xFF0F766E), Color(0xFF0891B2), Color(0xFF22D3EE)],
  );

  /// Warm coral-sunset gradient for calendar tiles and unread pills.
  static const coralGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [Color(0xFFF43F5E), AppColors.sunsetTangerine],
  );

  /// Indigo-violet gradient for group tiles and secondary gradient CTAs.
  static const indigoGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [Color(0xFF6D28D9), AppColors.vividViolet],
  );

  /// Outing date badge gradient (THU 31 DEC).
  static const dateBadgeGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [AppColors.electricViolet, AppColors.vividMagenta],
  );

  /// Active floating bottom-nav capsule gradient.
  static const navActiveGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [
      AppColors.vividViolet,
      AppColors.vividMagenta,
      AppColors.sunsetCoral,
    ],
  );

  /// Outgoing chat bubble gradient.
  static const chatOutgoingGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [AppColors.electricViolet, AppColors.vividMagenta],
  );

  static const selectedGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [Color(0xFF7C3AED), Color(0xFFEC4899)],
  );
  static const darkSelectedGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [Color(0xFF6D28D9), Color(0xFFBE185D)],
  );

  LinearGradient get panelGradient => LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [surfaceMuted, surface],
  );
  LinearGradient get featureGradient => LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [brandSoft, surface],
  );

  bool get isDark => background.computeLuminance() < 0.1;
  Color get success => isDark ? AppColors.emeraldMint : AppColors.emeraldDeep;
  Color get successSoft =>
      isDark ? const Color(0xFF0F352E) : const Color(0xFFDCFCE7);
  Color get warning => isDark ? AppColors.warmGold : const Color(0xFFB45309);
  Color get warningSoft =>
      isDark ? const Color(0xFF3B2B14) : const Color(0xFFFEF3C7);
  Color get danger => isDark ? AppColors.sunsetCoral : const Color(0xFFE11D48);
  Color get dangerSoft =>
      isDark ? const Color(0xFF401A24) : const Color(0xFFFFE4E6);
  Color get info => isDark ? AppColors.skyTeal : const Color(0xFF0284C7);
  Color get infoSoft =>
      isDark ? const Color(0xFF122D42) : const Color(0xFFE0F2FE);

  Color get outingAction => isDark ? AppColors.vividMagenta : danger;
  Color get outingActionSoft =>
      isDark ? const Color(0xFF3F1D3B) : const Color(0xFFFCE7F3);
  Color get groupAction =>
      isDark ? AppColors.cobaltBlue : const Color(0xFF1D4ED8);
  Color get groupActionSoft =>
      isDark ? const Color(0xFF172C52) : const Color(0xFFDBEAFE);
  Color get eventAction =>
      isDark ? AppColors.sunsetTangerine : const Color(0xFFC2410C);
  Color get eventActionSoft =>
      isDark ? const Color(0xFF3D2218) : const Color(0xFFFFEDD5);

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceMuted,
    Color? surfaceSoft,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? hint,
    Color? brand,
    Color? brandStrong,
    Color? brandSoft,
    Color? brandSoftBorder,
    Color? navBackground,
    Color? chipActive,
    Color? chipActiveText,
    Color? shadow,
    Color? inputFill,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      surfaceSoft: surfaceSoft ?? this.surfaceSoft,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      hint: hint ?? this.hint,
      brand: brand ?? this.brand,
      brandStrong: brandStrong ?? this.brandStrong,
      brandSoft: brandSoft ?? this.brandSoft,
      brandSoftBorder: brandSoftBorder ?? this.brandSoftBorder,
      navBackground: navBackground ?? this.navBackground,
      chipActive: chipActive ?? this.chipActive,
      chipActiveText: chipActiveText ?? this.chipActiveText,
      shadow: shadow ?? this.shadow,
      inputFill: inputFill ?? this.inputFill,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      surfaceSoft: Color.lerp(surfaceSoft, other.surfaceSoft, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      hint: Color.lerp(hint, other.hint, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      brandStrong: Color.lerp(brandStrong, other.brandStrong, t)!,
      brandSoft: Color.lerp(brandSoft, other.brandSoft, t)!,
      brandSoftBorder: Color.lerp(brandSoftBorder, other.brandSoftBorder, t)!,
      navBackground: Color.lerp(navBackground, other.navBackground, t)!,
      chipActive: Color.lerp(chipActive, other.chipActive, t)!,
      chipActiveText: Color.lerp(chipActiveText, other.chipActiveText, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
    );
  }
}
