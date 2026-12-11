import 'package:flutter/material.dart';

import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_filter_chips.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_floating_search_bar.dart';

class DiscoverHeader extends StatelessWidget {
  const DiscoverHeader({super.key, required this.catalog});

  final DiscoverMapProvider catalog;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
      final search = Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 6),
        child: DiscoverFloatingSearchBar(
          controller: catalog.searchController,
          onChanged: catalog.search,
        ),
      );
      final filters = DiscoverFilterChips(catalog: catalog);
      if (!keyboardOpen &&
          constraints.maxWidth >= 660 &&
          constraints.maxHeight < 440) {
        return Row(
          children: [
            Expanded(child: search),
            Expanded(child: filters),
          ],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          search,
          Offstage(offstage: keyboardOpen, child: filters),
        ],
      );
    },
  );
}
