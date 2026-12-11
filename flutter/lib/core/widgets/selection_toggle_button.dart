import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class SelectionToggleButton extends StatelessWidget {
  const SelectionToggleButton({
    super.key,
    required this.allSelected,
    required this.onPressed,
  });

  final bool allSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    child: Text(
      allSelected ? context.l10n.clearSelection : context.l10n.selectAll,
      style: TextStyle(
        color: AppColors.brand600,
        fontWeight: FontWeight.w800,
        fontSize: Responsive.fontSm,
      ),
    ),
  );
}
