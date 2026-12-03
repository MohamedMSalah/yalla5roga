import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';

class DiscoverGeographyFilter extends StatefulWidget {
  const DiscoverGeographyFilter({super.key, required this.catalog});

  final PlaceCatalogProvider catalog;

  @override
  State<DiscoverGeographyFilter> createState() =>
      _DiscoverGeographyFilterState();
}

class _DiscoverGeographyFilterState extends State<DiscoverGeographyFilter> {
  late CatalogGeographyScope _selection = widget.catalog.filters.geography;
  late Future<CatalogGeography?> _options = widget.catalog.loadGeography();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder<CatalogGeography?>(
      future: _options,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final options = snapshot.data;
        if (options == null) {
          return TextButton(
            onPressed: () => setState(() {
              _options = widget.catalog.loadGeography(force: true);
            }),
            child: Text(l10n.catalogRetry),
          );
        }
        final country = _valid(_selection.countryId, options.countries);
        final governorates = options.governorates
            .where((option) => option.parentId == country)
            .toList();
        final governorate = _valid(_selection.governorateId, governorates);
        final areas = options.areas
            .where((option) => option.parentId == governorate)
            .toList();
        final area = _valid(_selection.areaId, areas);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Responsive.spaceMd,
          children: [
            Text(l10n.catalogGeography, style: context.texts.titleLarge),
            _field(l10n.catalogCountry, country, options.countries, (id) {
              _select((countryId: id, governorateId: null, areaId: null));
            }),
            _field(l10n.catalogGovernorate, governorate, governorates, (id) {
              _select((countryId: country, governorateId: id, areaId: null));
            }),
            _field(l10n.catalogArea, area, areas, (id) {
              _select((
                countryId: country,
                governorateId: governorate,
                areaId: id,
              ));
            }),
            FilledButton(
              onPressed: () => Navigator.pop(context, (
                countryId: country,
                governorateId: governorate,
                areaId: area,
              )),
              child: Text(l10n.catalogApplyGeography),
            ),
          ],
        );
      },
    );
  }

  void _select(CatalogGeographyScope scope) =>
      setState(() => _selection = scope);

  String? _valid(String? id, List<CatalogGeographyOption> options) =>
      options.any((option) => option.id == id) ? id : null;

  Widget _field(
    String label,
    String? selected,
    List<CatalogGeographyOption> options,
    ValueChanged<String?> onChanged,
  ) {
    final locale = context.l10n.locale.languageCode;
    return DropdownButtonFormField<String>(
      key: ValueKey((label, selected)),
      isExpanded: true,
      initialValue: selected ?? '',
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem(value: '', child: Text(context.l10n.all)),
        for (final option in options)
          DropdownMenuItem(
            value: option.id,
            child: Text(option.label(locale), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: options.isEmpty
          ? null
          : (id) => onChanged(id == '' ? null : id),
    );
  }
}
