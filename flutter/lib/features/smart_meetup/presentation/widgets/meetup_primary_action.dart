import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';

class MeetupPrimaryAction extends StatelessWidget {
  const MeetupPrimaryAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.auto_awesome_rounded,
    this.loading = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final bool loading;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onPressed == null && !loading ? .5 : 1,
    child: Semantics(
      enabled: onPressed != null,
      child: GradientActionButton(
        label: label,
        icon: icon,
        onTap: onPressed,
        loading: loading,
        gradient: AppPalette.actionGradient,
        highlight: const LinearGradient(
          colors: [Colors.transparent, Colors.transparent],
        ),
        borderColor: Colors.white.withValues(alpha: .12),
        textStyle: context.texts.titleSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
        height: 56,
        radius: 21,
        iconSize: 22,
        glow: BoxShadow(
          color: context.palette.shadow,
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ),
    ),
  );
}
