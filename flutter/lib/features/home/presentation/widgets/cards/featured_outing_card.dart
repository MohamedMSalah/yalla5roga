import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/home_section_header.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/cards/outing_list_tile.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';

/// Select only a dated, non-terminal future plan; never label an old plan next.
Outing? nextHomeOuting(Iterable<Outing> outings, DateTime now) {
  Outing? next;
  for (final outing in outings) {
    final date = outing.scheduledAt;
    if (date == null ||
        !date.isAfter(now) ||
        outing.status == OutingStatus.past ||
        outing.status == OutingStatus.cancelled) {
      continue;
    }
    if (next == null || date.isBefore(next.scheduledAt!)) next = outing;
  }
  return next;
}

class NextUpSection extends StatelessWidget {
  const NextUpSection({super.key, this.onSeeAll});

  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (outing, loaded, error) = context.select(
      (OutingsProvider p) => (
        nextHomeOuting(p.outings, DateTime.now()),
        p.hasLoaded,
        p.outings.isEmpty ? p.errorMessage : null,
      ),
    );
    Widget content;
    if (outing != null) {
      content = OutingListTile(
        outing: outing,
        onTap: () => Get.to(() => EventPage(event: outing)),
      );
    } else if (error != null) {
      content = AppErrorState(
        message: error,
        onRetry: () => context.read<OutingsProvider>().load(forceRefresh: true),
      );
    } else if (!loaded) {
      content = const AppShimmer(child: ShimmerOutingTile());
    } else {
      content = AppEmptyState(
        icon: Icons.event_outlined,
        message: l10n.noUpcomingOutings,
        subtitle: l10n.noOutingsHint,
        compact: true,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionHeader(
          title: l10n.nextUp,
          icon: Icons.calendar_month_outlined,
          actionLabel: l10n.seeAll,
          onAction: onSeeAll,
        ),
        const SizedBox(height: 4),
        content,
      ],
    );
  }
}
