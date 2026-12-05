import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class MeetupFilterChip extends StatelessWidget {
  const MeetupFilterChip({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    this.onPressed,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => ActionChip(
    onPressed: onPressed,
    avatar: Icon(icon, size: 17, color: context.palette.brandStrong),
    label: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 4),
        const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
      ],
    ),
    backgroundColor: selected
        ? context.palette.brandSoft
        : context.palette.surface,
    side: BorderSide(
      color: selected
          ? context.palette.brandSoftBorder
          : context.palette.border,
    ),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
  );
}
