import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';

import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_filter_chips.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_floating_search_bar.dart';

class DiscoverHeader extends StatelessWidget {
  const DiscoverHeader({super.key, required this.catalog, this.onLandmark});

  final DiscoverMapProvider catalog;
  final void Function(DiscoveryAtlas, Landmark)? onLandmark;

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
          AtlasSuggestions(catalog: catalog, onLandmark: onLandmark),
          Offstage(offstage: keyboardOpen, child: filters),
        ],
      );
    },
  );
}

class AtlasSuggestions extends StatefulWidget {
  const AtlasSuggestions({super.key, required this.catalog, this.onLandmark});
  final DiscoverMapProvider catalog;
  final void Function(DiscoveryAtlas, Landmark)? onLandmark;
  @override
  State<AtlasSuggestions> createState() => _AtlasSuggestionsState();
}

class _AtlasSuggestionsState extends State<AtlasSuggestions> {
  Timer? _timer;
  DiscoveryAtlas? _atlas;
  List<AtlasEntry> _matches = const [];
  String _query = '';
  @override
  void initState() {
    super.initState();
    widget.catalog.searchController.addListener(_search);
    _search();
  }

  @override
  void didUpdateWidget(AtlasSuggestions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.catalog != oldWidget.catalog) {
      oldWidget.catalog.searchController.removeListener(_search);
      widget.catalog.searchController.addListener(_search);
      _search();
    }
  }

  void _search() {
    final value = widget.catalog.searchController.text.trim();
    if (_query == value) return;
    _query = value;
    _timer?.cancel();
    if (_matches.isNotEmpty) setState(() => _matches = const []);
    if (value.length < 2 || value.length > 120) return;
    _timer = Timer(const Duration(milliseconds: 220), () async {
      try {
        final atlas = await DiscoveryAtlas.shared;
        if (!mounted || _query != value) return;
        setState(() {
          _atlas = atlas;
          _matches = atlas.search(value);
        });
      } catch (_) {
        /* Ordinary catalogue search remains available. */
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.catalog.searchController.removeListener(_search);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final atlas = _atlas;
    final catalog = widget.catalog;
    if (atlas == null ||
        _query.length < 2 ||
        _query != catalog.filters.search.trim()) {
      return const SizedBox.shrink();
    }
    final lang = Localizations.localeOf(context).languageCode;
    final places = catalog.places
        .where((p) => !atlas.landmarks.containsKey(p.id))
        .take(catalog.loading ? 0 : 6);
    if (_matches.isEmpty && places.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 16 + MediaQuery.textScalerOf(context).scale(42),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final item in _matches)
            _choice(
              item is Landmark ? Icons.account_balance : Icons.map_outlined,
              item.label(lang),
              item is AtlasRegion && item.governorate
                  ? context.l10n.catalogGovernorate
                  : atlas.contextFor(item, lang),
              () {
                FocusScope.of(context).unfocus();
                if (item is AtlasRegion) {
                  catalog.explore(atlas, item);
                } else if (item is Landmark) {
                  catalog.cameraMoving();
                  catalog.mapController.focusSelection(item.point);
                  widget.onLandmark?.call(atlas, item);
                }
              },
            ),
          for (final place in places)
            _choice(
              switch (place.categoryId) {
                'cafe' || 'cafes' => Icons.local_cafe_outlined,
                'restaurant' || 'restaurants' => Icons.restaurant,
                _ => Icons.storefront_outlined,
              },
              place.toOutingPlace().displayName(lang),
              place.branchLabel,
              () {
                FocusScope.of(context).unfocus();
                catalog.revealHomePlace(place);
              },
            ),
        ],
      ),
    );
  }

  Widget _choice(
    IconData icon,
    String name,
    String area,
    VoidCallback select,
  ) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 8, bottom: 4),
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 2,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: select,
        child: SizedBox(
          width: 210,
          child: Row(
            children: [
              const SizedBox(width: 10),
              Icon(icon, color: context.palette.brandStrong, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.labelLarge,
                    ),
                    if (area.isNotEmpty)
                      Text(
                        area,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    ),
  );
}
