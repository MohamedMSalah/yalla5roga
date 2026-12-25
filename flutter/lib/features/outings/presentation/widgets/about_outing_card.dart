import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';

class AboutOutingCard extends StatelessWidget {
  const AboutOutingCard({super.key, this.description, this.onEdit});

  final String? description;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final text = description?.trim() ?? '';
    if (text.isEmpty) return const SizedBox.shrink();

    final style = OutingInfoStyle(context);
    final l10n = context.l10n;
    return OutingInfoPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const OutingIconBox(icon: Icons.article_outlined, size: 22),
              const SizedBox(width: OutingInfoStyle.itemSpacing),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.outingAboutTitle,
                    style: style.type(16, weight: FontWeight.w700),
                  ),
                ),
              ),
              if (onEdit != null)
                IconButton(
                  tooltip: l10n.editOuting,
                  onPressed: onEdit,
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 20,
                    color: style.secondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: OutingInfoStyle.itemSpacing),
          Text(
            text,
            style: style.type(14, color: style.secondary, height: 1.45),
          ),
        ],
      ),
    );
  }
}
