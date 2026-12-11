import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';

class DeveloperFooter extends StatelessWidget {
  const DeveloperFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        Icon(Icons.favorite_rounded, color: context.palette.brand, size: 15.w),
        Responsive.spaceSm.gapH,
        Text(
          l10n.developerFooterPassion,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        Responsive.spaceXs.gapH,
        Text(l10n.developerFooterLove, textAlign: TextAlign.center),
        Responsive.spaceSm.gapH,
        Text(
          l10n.developerCopyright(DateTime.now().year),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: context.palette.textMuted),
        ),
      ],
    );
  }
}
