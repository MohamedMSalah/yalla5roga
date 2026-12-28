import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';

class GroupActionButton extends StatelessWidget {
  const GroupActionButton({
    super.key,
    required this.label,
    required this.icon,
    this.onTap,
    this.destructive = false,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool destructive, loading;

  @override
  Widget build(BuildContext context) {
    final gradient = destructive
        ? const LinearGradient(
            colors: [AppColors.vividMagenta, AppColors.sunsetCoral],
          )
        : AppPalette.actionGradient;
    return GradientActionButton(
      label: label,
      icon: icon,
      iconColor: Colors.white,
      iconSize: destructive ? 22 : 24,
      onTap: onTap,
      loading: loading,
      gradient: gradient,
      highlight: const LinearGradient(
        colors: [Color(0x24FFFFFF), Colors.transparent],
      ),
      glow: AppShadows.glow(
        destructive ? AppColors.sunsetCoral : AppColors.vividMagenta,
        alpha: 0.25,
      ).first,
      borderColor: Colors.white.withValues(alpha: 0.24),
      textStyle: context.texts.titleMedium?.copyWith(
        color: Colors.white,
        fontSize: destructive ? 15 : 17,
        fontWeight: FontWeight.w700,
      ),
      radius: 32,
      height: 48,
    );
  }
}
