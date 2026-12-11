import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';

class SelectablePersonCard extends StatelessWidget {
  const SelectablePersonCard({
    super.key,
    required this.avatar,
    required this.name,
    required this.subtitle,
    required this.selected,
    required this.onToggle,
  });

  final Widget avatar;
  final String name;
  final String subtitle;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onToggle,
    color: selected ? context.palette.brandSoft : null,
    child: Row(
      children: [
        avatar,
        12.gapW,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                subtitle,
                style: TextStyle(
                  color: context.palette.textMuted,
                  fontSize: 10.sp,
                ),
              ),
            ],
          ),
        ),
        Checkbox(
          value: selected,
          activeColor: AppColors.brand600,
          onChanged: (_) => onToggle(),
        ),
      ],
    ),
  );
}
