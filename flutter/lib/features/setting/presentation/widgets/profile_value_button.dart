import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';

class ProfileValueButton extends StatelessWidget {
  const ProfileValueButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.value = '',
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 56),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      onPressed: onPressed,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: context.texts.labelLarge),
                if (value.isNotEmpty)
                  Text(value, style: context.texts.bodyLarge),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(icon, size: 20),
        ],
      ),
    );
  }
}
