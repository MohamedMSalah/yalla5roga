import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/section_header.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_style.dart';

class OutingsFeedSectionHeader extends StatelessWidget {
  const OutingsFeedSectionHeader({
    super.key,
    required this.title,
    required this.icon,
    required this.label,
    required this.onAction,
  });

  final String title;
  final IconData icon;
  final String label;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final style = OutingsStyle(context);
    return SliverPadding(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 2, 4),
      sliver: SliverToBoxAdapter(
        child: SectionHeader(
          title: title,
          icon: icon,
          iconColor: style.accent,
          iconSize: 25,
          titleStyle: style.label(context, 20, weight: FontWeight.w700),
          trailing: TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: style.text,
              minimumSize: const Size(0, 29),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              tapTargetSize: MaterialTapTargetSize.padded,
              backgroundColor: style.dark
                  ? const Color(0xFF241F30)
                  : const Color(0xFFF3EAF9),
              side: BorderSide(color: style.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(label, style: style.label(context, 12))),
                const SizedBox(width: 4),
                Icon(context.chevronForward, size: 16, color: style.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
