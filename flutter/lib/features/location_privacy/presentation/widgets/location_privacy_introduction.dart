import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';

class LocationPrivacyIntroduction extends StatelessWidget {
  const LocationPrivacyIntroduction({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return AppCard(
      color: palette.brandSoft,
      borderColor: palette.brandSoftBorder,
      showBorder: true,
      radius: 20,
      child: Column(
        children: [
          ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: SizedBox(
                height: 52,
                width: 64,
                child: Stack(
                  alignment: AlignmentDirectional.center,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: 12,
                        bottom: 6,
                      ),
                      child: Icon(
                        Icons.location_on,
                        size: 32,
                        color: palette.brandStrong,
                      ),
                    ),
                    Align(
                      alignment: AlignmentDirectional.bottomEnd,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: 9,
                          bottom: 7,
                        ),
                        child: Icon(
                          Icons.shield,
                          size: 22,
                          color: palette.brand,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.locationPrivacyControlTitle,
            textAlign: TextAlign.center,
            style: context.texts.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.locationPrivacyControlHint,
            textAlign: TextAlign.center,
            style: context.texts.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
