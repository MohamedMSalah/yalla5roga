import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/lists/outings_list.dart';

class OutingHistoryList extends StatelessWidget {
  const OutingHistoryList({super.key, required this.outings});

  final OutingsProvider outings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final history = outings.history;
    return ListView(
      padding: Responsive.pagePadding(),
      children: [
        Text(l10n.outingHistoryHint, style: context.texts.titleMedium),
        Responsive.spaceMd.gapH,
        if (!outings.hasLoaded && outings.errorMessage == null)
          const AppShimmer(child: ShimmerOutingList(count: 3))
        else if (outings.errorMessage != null && history.isEmpty)
          AppErrorState(
            message: l10n.dataLoadFailed,
            onRetry: () => outings.load(forceRefresh: true),
          )
        else
          OutingsList(
            items: history,
            emptyMessage: l10n.noOutingHistory,
            heroSurface: 'outing-history',
          ),
      ],
    );
  }
}
