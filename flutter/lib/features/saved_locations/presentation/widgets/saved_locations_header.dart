import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/core/widgets/app_section_header.dart';

class SavedLocationsHeader extends StatelessWidget {
  const SavedLocationsHeader({super.key, required this.isOffline});

  final bool isOffline;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppSectionHeader(
        title: context.l10n.savedLocationList,
        titleStyle: context.texts.titleLarge,
        icon: Icons.bookmark_border_rounded,
        iconGap: AppSpacing.sm,
      ),
      if (isOffline) ...[
        const SizedBox(height: AppSpacing.compact),
        const AppOfflineIndicator(isOffline: true),
      ],
    ],
  );
}
