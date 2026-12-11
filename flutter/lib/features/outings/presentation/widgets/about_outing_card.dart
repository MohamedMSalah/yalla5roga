import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';

class AboutOutingCard extends StatelessWidget {
  const AboutOutingCard({super.key});

  @override
  Widget build(BuildContext context) {
    final style = OutingInfoStyle(context);
    final l10n = context.l10n;
    return OutingInfoPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.article_outlined, color: style.icon, size: 22),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.outingAboutTitle,
                    style: style.type(17, weight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.noGroupBio,
                  style: style.type(13, color: style.secondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
