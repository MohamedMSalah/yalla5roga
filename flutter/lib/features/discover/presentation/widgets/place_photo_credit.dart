import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';

class PlacePhotoCredit extends StatelessWidget {
  const PlacePhotoCredit({super.key, required this.credit});

  final DiscoverPhotoCredit credit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = context.texts.bodySmall;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      children: [
        Text(
          l10n.placePhotoCredit(credit.attribution),
          style: style?.copyWith(color: context.palette.textSecondary),
        ),
        if (credit.sourceUrl case final url?)
          TextButton(
            onPressed: () => AppLauncher.open(url),
            child: Text(l10n.placePhotoSource),
          ),
        if (credit.license case final license?)
          if (credit.licenseUrl case final url?)
            TextButton(
              onPressed: () => AppLauncher.open(url),
              child: Text(license),
            )
          else
            Text(license, style: style),
      ],
    );
  }
}
