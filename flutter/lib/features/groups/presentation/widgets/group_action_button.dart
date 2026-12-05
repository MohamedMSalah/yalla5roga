import 'package:flutter/material.dart';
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
    final foreground = destructive
        ? const Color(0xFF53172E)
        : const Color(0xFF26143F);
    return GradientActionButton(
      label: label,
      icon: icon,
      iconColor: foreground,
      iconSize: destructive ? 22 : 24,
      onTap: onTap,
      loading: loading,
      gradient: LinearGradient(
        colors: destructive
            ? const [Color(0xFFF55D97), Color(0xFFEB6197), Color(0xFFF46FA4)]
            : const [Color(0xFFE2CDFC), Color(0xFFD4B9F9), Color(0xFFCBB0F5)],
      ),
      highlight: const LinearGradient(
        colors: [Color(0x14FFFFFF), Colors.transparent],
      ),
      borderColor: const Color(0x66FFFFFF),
      textStyle: context.texts.titleMedium?.copyWith(
        color: foreground,
        fontSize: destructive ? 15 : 17,
        fontWeight: FontWeight.w700,
      ),
      radius: 32,
      height: 48,
    );
  }
}
