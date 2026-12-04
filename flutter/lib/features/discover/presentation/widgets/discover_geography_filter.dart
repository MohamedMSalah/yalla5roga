import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/domain/entities/catalog_search_text.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_filter_sheet.dart';

typedef DiscoverGeographySelection = ({
  CatalogGeographyScope scope,
  CatalogGeographyOption? option,
});

class DiscoverGeographyFilter extends StatefulWidget {
  const DiscoverGeographyFilter({super.key, required this.catalog});

  final DiscoverMapProvider catalog;

  @override
  State<DiscoverGeographyFilter> createState() =>
      _DiscoverGeographyFilterState();
}

class _DiscoverGeographyFilterState extends State<DiscoverGeographyFilter> {
  final _search = TextEditingController();
  late CatalogGeographyScope _selection = widget.catalog.filters.geography;
  late Future<CatalogGeography?> _options = widget.catalog.loadGeography();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _select(CatalogGeographyScope selected) =>
      setState(() => _selection = selected);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = l10n.locale.languageCode;
    return FutureBuilder<CatalogGeography?>(
      future: _options,
      builder: (context, snapshot) {
        final options = snapshot.data;
        final countries = {
          for (final item in options?.countries ?? <CatalogGeographyOption>[])
            item.id: item,
        };
        final governorates = {
          for (final item
              in options?.governorates ?? <CatalogGeographyOption>[])
            item.id: item,
        };
        final areas = {
          for (final item in options?.areas ?? <CatalogGeographyOption>[])
            item.id: item,
        };
        final country = countries[_selection.countryId];
        final governorate = governorates[_selection.governorateId];
        final area = areas[_selection.areaId];
        final query = _search.text.trim();
        final entries =
            [
                  if (query.isNotEmpty || country == null)
                    for (final entry in countries.values)
                      (
                        entry: entry,
                        country: entry,
                        governorate: null as CatalogGeographyOption?,
                        area: null as CatalogGeographyOption?,
                        path: <CatalogGeographyOption>[],
                      ),
                  for (final entry in governorates.values)
                    if (query.isNotEmpty ||
                        (country != null &&
                            governorate == null &&
                            entry.parentId == country.id))
                      if (countries[entry.parentId] case final parent?)
                        (
                          entry: entry,
                          country: parent,
                          governorate: entry,
                          area: null as CatalogGeographyOption?,
                          path: [parent],
                        ),
                  for (final entry in areas.values)
                    if (query.isNotEmpty ||
                        (governorate != null &&
                            entry.parentId == governorate.id))
                      if (governorates[entry.parentId] case final parent?)
                        if (countries[parent.parentId] case final grandparent?)
                          (
                            entry: entry,
                            country: grandparent,
                            governorate: parent,
                            area: entry,
                            path: [grandparent, parent],
                          ),
                ]
                .where(
                  (node) => catalogTextMatches(query, [
                    node.entry.nameEn,
                    node.entry.nameAr,
                    ...node.entry.aliases,
                  ]),
                )
                .toList(growable: false);
        final loading = snapshot.connectionState != ConnectionState.done;
        return DiscoverFilterSheet(
          title: l10n.discoverLocation,
          search: DiscoverFilterSearch(
            label: l10n.discoverSearchLocations,
            controller: _search,
            onChanged: (_) => setState(() {}),
          ),
          onClear: _selection == allCatalogGeography
              ? null
              : () => Navigator.pop(context, (
                  scope: allCatalogGeography,
                  option: null as CatalogGeographyOption?,
                )),
          onApply: options == null
              ? null
              : () => Navigator.pop(context, (
                  scope: _selection,
                  option: area ?? governorate ?? country,
                )),
          slivers: [
            if (loading)
              const SliverToBoxAdapter(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (options == null)
              SliverToBoxAdapter(
                child: Center(
                  child: TextButton(
                    onPressed: () => setState(() {
                      _options = widget.catalog.loadGeography(force: true);
                    }),
                    child: Text(l10n.catalogRetry),
                  ),
                ),
              )
            else ...[
              if (query.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (country != null)
                          Wrap(
                            spacing: 8,
                            children: [
                              TextButton(
                                onPressed: () => _select(allCatalogGeography),
                                child: Text(l10n.catalogCountry),
                              ),
                              TextButton(
                                onPressed: governorate == null
                                    ? null
                                    : () => _select((
                                        countryId: country.id,
                                        governorateId: null,
                                        areaId: null,
                                      )),
                                child: Text(country.label(language)),
                              ),
                              if (governorate != null)
                                TextButton(
                                  onPressed: area == null
                                      ? null
                                      : () => _select((
                                          countryId: country.id,
                                          governorateId: governorate.id,
                                          areaId: null,
                                        )),
                                  child: Text(governorate.label(language)),
                                ),
                            ],
                          ),
                        Text(
                          governorate != null
                              ? l10n.catalogArea
                              : country != null
                              ? l10n.catalogGovernorate
                              : l10n.catalogCountry,
                          style: context.texts.labelLarge,
                        ),
                      ],
                    ),
                  ),
                ),
              if (entries.isEmpty)
                DiscoverFilterOptionsMessage(
                  message: l10n.discoverNoFilterOptions,
                ),
              SliverList.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final node = entries[index];
                  final scope = (
                    countryId: node.country.id,
                    governorateId: node.governorate?.id,
                    areaId: node.area?.id,
                  );
                  return ListTile(
                    selected: _selection == scope,
                    title: Text(node.entry.label(language)),
                    subtitle: query.isEmpty || node.path.isEmpty
                        ? null
                        : Text(
                            node.path
                                .map((item) => item.label(language))
                                .join(' / '),
                          ),
                    trailing: node.area == null
                        ? Icon(
                            Directionality.of(context) == TextDirection.ltr
                                ? Icons.chevron_right
                                : Icons.chevron_left,
                          )
                        : _selection == scope
                        ? const Icon(Icons.check_rounded)
                        : null,
                    onTap: () {
                      _search.clear();
                      FocusScope.of(context).unfocus();
                      _select(scope);
                    },
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}
