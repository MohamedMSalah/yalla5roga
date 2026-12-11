import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_catalog_filters.dart';
import 'package:yalla_5roga/features/discover/domain/entities/catalog_search_text.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_filter_sheet.dart';

typedef DiscoverTaxonomySelection = ({Set<String> ids, Set<String> groups});

class DiscoverTaxonomyFilter extends StatefulWidget {
  const DiscoverTaxonomyFilter({
    super.key,
    required this.catalog,
    required this.vibes,
  });

  final DiscoverMapProvider catalog;
  final bool vibes;

  @override
  State<DiscoverTaxonomyFilter> createState() => _DiscoverTaxonomyFilterState();
}

class _DiscoverTaxonomyFilterState extends State<DiscoverTaxonomyFilter> {
  final _search = TextEditingController();
  late final Set<String> _ids = {
    ...(widget.vibes
        ? widget.catalog.filters.vibes
        : widget.catalog.filters.categories),
  };
  late final Set<String> _groups = {
    if (!widget.vibes) ...widget.catalog.filters.categoryGroups,
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.catalog,
    builder: (context, _) {
      final l10n = context.l10n;
      final catalog = widget.catalog;
      final title = widget.vibes ? l10n.placeVibes : l10n.discoverCategory;
      final items = widget.vibes ? catalog.vibes : catalog.categories;
      final language = l10n.locale.languageCode;
      final query = _search.text.trim();
      final groups = <String, List<CatalogDefinition>>{};
      final flat = <CatalogDefinition>[];
      for (final item in items) {
        if (!widget.vibes && item.group.isNotEmpty) {
          (groups[item.group] ??= []).add(item);
        } else if (_matches(item, query)) {
          flat.add(item);
        }
      }
      final definitions = {
        for (final item in catalog.categoryGroups) item.id: item,
      };
      final sections = <Widget>[];
      for (final MapEntry(key: id, value: members) in groups.entries) {
        final group = definitions[id];
        final label = group?.label(language) ?? l10n.catalogGroup(id);
        final groupMatches = group == null
            ? catalogTextMatches(query, [label, id])
            : _matches(group, query);
        final matching = groupMatches
            ? members
            : members.where((item) => _matches(item, query));
        if (matching.isEmpty) continue;
        final isSelected = _groups.contains(id);
        final selectedCount = members
            .where((item) => _ids.contains(item.id))
            .length;
        sections.add(
          ExpansionTile(
            key: ValueKey((id, query.isNotEmpty)),
            initiallyExpanded: query.isNotEmpty,
            leading: Checkbox(
              semanticLabel: label,
              tristate: true,
              value: isSelected || selectedCount == members.length
                  ? true
                  : selectedCount == 0
                  ? false
                  : null,
              onChanged: (_) => setState(() {
                _ids.removeAll(members.map((item) => item.id));
                if (isSelected || selectedCount == members.length) {
                  _groups.remove(id);
                } else {
                  _groups.add(id);
                }
              }),
            ),
            title: Text(label),
            children: [
              for (final item in matching)
                _option(item, isSelected: isSelected, siblings: members),
            ],
          ),
        );
      }
      return DiscoverFilterSheet(
        title: title,
        search: DiscoverFilterSearch(
          label: l10n.discoverSearchOptions,
          controller: _search,
          onChanged: (_) => setState(() {}),
        ),
        onClear: _ids.isEmpty && _groups.isEmpty
            ? null
            : () =>
                  Navigator.pop(context, (ids: <String>{}, groups: <String>{})),
        onApply: () => Navigator.pop(context, (
          ids: Set<String>.of(_ids),
          groups: Set<String>.of(_groups),
        )),
        slivers: [
          if (sections.isEmpty && flat.isEmpty)
            DiscoverFilterOptionsMessage(
              message: items.isEmpty
                  ? l10n.discoverFilterOptionsUnavailable
                  : l10n.discoverNoFilterOptions,
            ),
          SliverList.list(children: sections),
          SliverList.builder(
            itemCount: flat.length,
            itemBuilder: (context, index) => _option(flat[index]),
          ),
        ],
      );
    },
  );

  bool _matches(CatalogDefinition item, String query) =>
      catalogTextMatches(query, [item.nameEn, item.nameAr, item.id]);

  Widget _option(
    CatalogDefinition item, {
    bool isSelected = false,
    List<CatalogDefinition> siblings = const [],
  }) => CheckboxListTile(
    key: ValueKey(item.id),
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(item.label(context.l10n.locale.languageCode)),
    secondary: Icon(catalogIcon(item.icon, false), size: 18),
    value: isSelected || _ids.contains(item.id),
    onChanged: (checked) => setState(() {
      if (isSelected) {
        _groups.remove(item.group);
        _ids.addAll(siblings.map((entry) => entry.id));
      }
      if (checked ?? false) {
        _ids.add(item.id);
      } else {
        _ids.remove(item.id);
      }
    }),
  );
}

class DiscoverBrandFilter extends StatefulWidget {
  const DiscoverBrandFilter({super.key, required this.catalog});

  final DiscoverMapProvider catalog;

  @override
  State<DiscoverBrandFilter> createState() => _DiscoverBrandFilterState();
}

class _DiscoverBrandFilterState extends State<DiscoverBrandFilter> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.catalog,
    builder: (context, _) {
      final l10n = context.l10n;
      final catalog = widget.catalog;
      final brands = catalog.brands
          .where(
            (brand) =>
                catalogTextMatches(_search.text, [brand.nameEn, brand.nameAr]),
          )
          .toList(growable: false);
      return DiscoverFilterSheet(
        title: l10n.discoverBrand,
        search: DiscoverFilterSearch(
          label: l10n.discoverSearchOptions,
          controller: _search,
          onChanged: (_) => setState(() {}),
        ),
        onClear: catalog.filters.brandId == null
            ? null
            : () => Navigator.pop(context, ''),
        slivers: [
          if (brands.isEmpty)
            DiscoverFilterOptionsMessage(
              message: catalog.brands.isEmpty
                  ? l10n.discoverFilterOptionsUnavailable
                  : l10n.discoverNoFilterOptions,
            ),
          SliverList.builder(
            itemCount: brands.length,
            itemBuilder: (context, index) {
              final brand = brands[index];
              final selected = brand.id == catalog.filters.brandId;
              return ListTile(
                title: Text(brand.label(l10n.locale.languageCode)),
                selected: selected,
                trailing: selected ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(context, brand.id),
              );
            },
          ),
        ],
      );
    },
  );
}
