import 'package:flutter/material.dart';

/// Logical sizes. Responsive scales these values; touch targets never shrink.
abstract final class AppSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const compact = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class AppRadii {
  static const small = 12.0;
  static const control = 16.0;
  static const card = 24.0;
  static const sheet = 28.0;
  static const pill = 999.0;
}

abstract final class AppSizes {
  static const touchTarget = 48.0;
  static const button = 52.0;
  static const icon = 20.0;
  static const navItem = 54.0;
  static const navIcon = 23.0;
}

abstract final class AppTypography {
  static const navigationLabel = 12.0;
  static const compactNavigationLabel = 11.0;
  static const caption = 12.0;
  static const body = 14.0;
  static const title = 16.0;
  static const heading = 22.0;
  static const display = 32.0;
}

abstract final class AppShadows {
  static List<BoxShadow> card(Color color) => [
    BoxShadow(color: color, blurRadius: 18, offset: const Offset(0, 6)),
  ];
  static List<BoxShadow> floating(Color color) => [
    BoxShadow(color: color, blurRadius: 28, offset: const Offset(0, 10)),
  ];
  static List<BoxShadow> glow(Color color, {double alpha = 0.35}) => [
    BoxShadow(
      color: color.withValues(alpha: alpha),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ];
}
