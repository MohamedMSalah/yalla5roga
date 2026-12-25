import 'package:flutter/material.dart';

import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';

class OutingInfoActions extends StatelessWidget {
  const OutingInfoActions({super.key, required this.actions});
  final List<OutingDetailAction> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final scale = MediaQuery.textScalerOf(context).scale(12);
      final columns = limits.maxWidth >= 460 && scale <= 15
          ? actions.length
          : limits.maxWidth >= 260 && scale <= 18
          ? (actions.length <= 3 ? actions.length : 3)
          : limits.maxWidth >= 215 && scale <= 24
          ? 2
          : 1;
      return Column(
        children: [
          for (var start = 0; start < actions.length; start += columns) ...[
            if (start > 0) const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (
                    var index = start;
                    index < (start + columns).clamp(0, actions.length);
                    index++
                  ) ...[
                    if (index > start) const SizedBox(width: 8),
                    Expanded(child: actions[index]),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class OutingDetailAction extends StatelessWidget {
  const OutingDetailAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.detail,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final style = OutingInfoStyle(context);
    return OutingInfoPanel(
      radius: 14,
      gradient: primary ? OutingInfoStyle.purple : null,
      outline: primary ? const Color(0xFF6C3A99) : null,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: primary ? Colors.white : style.icon, size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: style.type(11, color: primary ? Colors.white : style.text),
            ),
            if (detail != null)
              Text(detail!, textAlign: TextAlign.center, style: style.type(11)),
          ],
        ),
      ),
    );
  }
}
