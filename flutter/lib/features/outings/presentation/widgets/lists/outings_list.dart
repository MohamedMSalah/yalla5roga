import 'package:yalla_5roga/core/widgets/section_header.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/cards/outing_list_tile.dart';

/// Outings list: optional title + outing cards / empty state.
class OutingsList extends StatelessWidget {
  const OutingsList({
    super.key,
    this.title,
    this.limit,
    this.items,
    this.emptyMessage,
  });

  final String? title;
  final int? limit;
  final List<Outing>? items;
  final String? emptyMessage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final store = context.watch<OutingsProvider>();
    final outings = this.items ?? store.outings;
    final items = limit == null ? outings : outings.take(limit!).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          SectionHeader(title: title!, icon: Icons.calendar_month_outlined),
          Responsive.spaceSm.gapH,
        ],
        if (items.isEmpty)
          AppEmptyState(
            icon: Icons.explore_outlined,
            message: emptyMessage ?? l10n.noOutings,
            subtitle: emptyMessage == null ? l10n.noOutingsHint : null,
            compact: true,
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final outing = items[index];
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == items.length - 1 ? 0 : 8,
                ),
                child: OutingListTile(
                  outing: outing,
                  onTap: () => Get.to(() => EventPage(event: outing)),
                ),
              );
            },
          ),
      ],
    );
  }
}
