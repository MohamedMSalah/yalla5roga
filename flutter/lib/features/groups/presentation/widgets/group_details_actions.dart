import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class GroupActionsRow extends StatelessWidget {
  const GroupActionsRow({
    super.key,
    required this.onCreate,
    required this.onMeetup,
  });

  final VoidCallback onCreate;
  final VoidCallback onMeetup;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm.w,
      children: [
        Expanded(child: CreateOutingButton(onPressed: onCreate)),
        Expanded(child: SmartMeetButton(onPressed: onMeetup)),
      ],
    ),
  );
}

class CreateOutingButton extends StatelessWidget {
  const CreateOutingButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _GroupActionButton(
    label: context.l10n.createOuting,
    icon: Icons.add_rounded,
    gradient: AppPalette.sunsetGradient,
    glowColor: AppColors.vividMagenta,
    borderColor: Colors.white.withValues(alpha: 0.28),
    onPressed: onPressed,
  );
}

class SmartMeetButton extends StatelessWidget {
  const SmartMeetButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _GroupActionButton(
    label: context.l10n.groupSmartMeetAction,
    icon: Icons.auto_fix_high_rounded,
    gradient: AppPalette.tealGlowGradient,
    glowColor: const Color(0xFF22D3EE),
    borderColor: const Color(0xFF67E8F9).withValues(alpha: 0.55),
    onPressed: onPressed,
  );
}

class _GroupActionButton extends StatelessWidget {
  const _GroupActionButton({
    required this.label,
    required this.icon,
    required this.gradient,
    required this.glowColor,
    required this.borderColor,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final LinearGradient gradient;
  final Color glowColor;
  final Color borderColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: gradient,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: borderColor),
      boxShadow: AppShadows.glow(glowColor, alpha: 0.28),
    ),
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(AppSizes.touchTarget),
        shape: const StadiumBorder(),
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.sm.w,
          vertical: AppSpacing.sm,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: AppSpacing.xs.w,
        children: [
          Icon(icon, size: 20, color: Colors.white),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: context.texts.labelLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
