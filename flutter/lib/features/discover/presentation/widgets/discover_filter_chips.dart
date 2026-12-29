import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_filter_sheet.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_geography_filter.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_taxonomy_filter.dart';

class DiscoverFilterChips extends StatefulWidget {
  const DiscoverFilterChips({super.key, required this.catalog});

  final DiscoverMapProvider catalog;

  @override
  State<DiscoverFilterChips> createState() => _DiscoverFilterChipsState();
}

class _DiscoverFilterChipsState extends State<DiscoverFilterChips> {
  bool _sheetOpen = false;
  DiscoverGeographySelection? _geographySelection;
  DiscoverMapProvider get catalog => widget.catalog;

  Future<T?> _showSheet<T>(WidgetBuilder builder) async {
    if (_sheetOpen) return null;
    _sheetOpen = true;
    try {
      return await DiscoverFilterSheet.show<T>(context, builder);
    } finally {
      _sheetOpen = false;
    }
  }

  Future<void> _taxonomy({required bool vibes}) async {
    final selection = await _showSheet<DiscoverTaxonomySelection>(
      (_) => DiscoverTaxonomyFilter(catalog: catalog, vibes: vibes),
    );
    if (!mounted || selection == null) return;
    final filters = catalog.filters;
    await catalog.update(
      vibes
          ? filters.copyWith(vibes: selection.ids)
          : filters.copyWith(
              categories: selection.ids,
              categoryGroups: selection.groups,
            ),
    );
  }

  Future<void> _location() async {
    final selection = await _showSheet<DiscoverGeographySelection>(
      (_) => DiscoverGeographyFilter(catalog: catalog),
    );
    if (!mounted || selection == null) return;
    setState(() => _geographySelection = selection);
    await catalog.update(catalog.filters.copyWith(geography: selection.scope));
  }

  Future<void> _brand() async {
    final brand = await _showSheet<String>(
      (_) => DiscoverBrandFilter(catalog: catalog),
    );
    if (!mounted || brand == null) return;
    await catalog.update(
      catalog.filters.copyWith(brandId: brand, clearBrand: brand.isEmpty),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filters = catalog.filters;
    final language = l10n.locale.languageCode;
    final distance = catalog.activeDistanceKm;
    final categoryCount =
        filters.categories.length + filters.categoryGroups.length;
    final all =
        !catalog.privateOnly &&
        categoryCount == 0 &&
        filters.vibes.isEmpty &&
        filters.budgets.isEmpty &&
        filters.brandId == null &&
        distance == null &&
        !filters.hasGeography &&
        !filters.hasRatingCriteria;
    final category = categoryCount == 1
        ? [
            ...catalog.categories.where(
              (item) => filters.categories.contains(item.id),
            ),
            ...catalog.categoryGroups.where(
              (item) => filters.categoryGroups.contains(item.id),
            ),
          ].firstOrNull?.label(language)
        : null;
    final vibe = filters.vibes.length == 1
        ? catalog.vibes
              .where((item) => filters.vibes.contains(item.id))
              .firstOrNull
              ?.label(language)
        : null;
    final brand = catalog.brands
        .where((item) => item.id == filters.brandId)
        .firstOrNull
        ?.label(language);
    final geography = _geographySelection;
    final selectedRegion = catalog.mapRegion;
    final minimum = filters.minRating;
    final ratingValue = [
      if (filters.topRated) l10n.discoverTopRated,
      if (minimum != null)
        '${l10n.digits(minimum.toStringAsFixed(1))}${minimum == 5 ? '' : '+'}',
    ].join(' ');
    const budgets = {'low': r'$', 'medium': r'$$', 'high': r'$$$'};
    final budget = filters.budgets.firstOrNull;

    final chips = <({bool active, Widget widget})>[
      (
        active: categoryCount > 0,
        widget: _action(
          key: const ValueKey('discover-category-filter'),
          label: _label(l10n.discoverCategory, categoryCount, category),
          icon: Icons.category_outlined,
          selected: categoryCount > 0,
          expandable: true,
          onTap: () => _taxonomy(vibes: false),
        ),
      ),
      (
        active: filters.hasRatingCriteria,
        widget: _menu<({double? minimum, bool top})>(
          key: const ValueKey('discover-rating-filter'),
          title: l10n.discoverRating,
          label: _label(
            l10n.discoverRating,
            filters.hasRatingCriteria ? 1 : 0,
            ratingValue,
          ),
          icon: Icons.star_outline_rounded,
          selected: filters.hasRatingCriteria,
          options: [
            CheckedPopupMenuItem(
              checked: !filters.hasRatingCriteria,
              value: (minimum: null, top: false),
              child: Text(l10n.discoverAnyRating),
            ),
            for (final option in const <double>[3, 3.5, 4, 4.5, 5])
              CheckedPopupMenuItem(
                checked: option == minimum,
                value: (minimum: option, top: filters.topRated),
                child: Text(
                  option == 5
                      ? l10n.discoverExactRating(l10n.digits('5.0'))
                      : l10n.minimumPlaceRating(
                          l10n.digits(option.toStringAsFixed(1)),
                        ),
                ),
              ),
            const PopupMenuDivider(),
            CheckedPopupMenuItem(
              checked: filters.topRated,
              value: (minimum: minimum, top: !filters.topRated),
              child: Text(l10n.discoverTopRated),
            ),
          ],
          onSelected: (next) => catalog.update(
            catalog.filters.copyWith(
              minRating: next.minimum,
              clearMinRating: next.minimum == null,
              topRated: next.top,
            ),
          ),
        ),
      ),
      (
        active: budget != null,
        widget: _menu<String>(
          key: const ValueKey('discover-budget-filter'),
          title: l10n.discoverBudget,
          label: _label(
            l10n.discoverBudget,
            filters.budgets.length,
            budgets[budget],
          ),
          icon: Icons.payments_outlined,
          selected: budget != null,
          options: [
            CheckedPopupMenuItem(
              value: '',
              checked: budget == null,
              child: Text(l10n.discoverAnyBudget),
            ),
            for (final MapEntry(key: id, value: label) in budgets.entries)
              CheckedPopupMenuItem(
                value: id,
                checked: filters.budgets.contains(id),
                child: Text(label, semanticsLabel: l10n.discoverBudgetTier(id)),
              ),
          ],
          onSelected: (id) => catalog.update(
            catalog.filters.copyWith(budgets: id.isEmpty ? {} : {id}),
          ),
        ),
      ),
      (
        active: filters.vibes.isNotEmpty,
        widget: _action(
          key: const ValueKey('discover-vibes-filter'),
          label: _label(l10n.placeVibes, filters.vibes.length, vibe),
          icon: Icons.auto_awesome_outlined,
          selected: filters.vibes.isNotEmpty,
          expandable: true,
          onTap: () => _taxonomy(vibes: true),
        ),
      ),
      (
        active: filters.hasGeography,
        widget: _action(
          key: const ValueKey('discover-location-filter'),
          label: _label(
            l10n.discoverLocation,
            filters.hasGeography ? 1 : 0,
            selectedRegion != null &&
                    selectedRegion.id ==
                        (filters.geography.areaId ??
                            filters.geography.governorateId)
                ? selectedRegion.label(language)
                : geography?.scope == filters.geography
                ? geography?.option?.label(language)
                : null,
          ),
          icon: Icons.map_outlined,
          selected: filters.hasGeography,
          expandable: true,
          onTap: _location,
        ),
      ),
      (
        active: filters.brandId != null,
        widget: _action(
          key: const ValueKey('discover-brand-filter'),
          label: _label(
            l10n.discoverBrand,
            filters.brandId == null ? 0 : 1,
            brand,
          ),
          icon: Icons.storefront_outlined,
          selected: filters.brandId != null,
          expandable: true,
          onTap: _brand,
        ),
      ),
      (
        active: distance != null,
        widget: _menu<double>(
          key: const ValueKey('discover-distance-filter'),
          title: l10n.catalogDistance,
          label: _label(
            l10n.catalogDistance,
            distance == null ? 0 : 1,
            distance == null ? null : l10n.catalogKm(distance),
          ),
          icon: Icons.near_me_outlined,
          selected: distance != null,
          options: [
            CheckedPopupMenuItem(
              value: 0.0,
              checked: distance == null,
              child: Text(l10n.discoverAnyDistance),
            ),
            for (final option in const <double>[1, 5, 10, 25, 50])
              CheckedPopupMenuItem(
                value: option,
                checked: distance == option,
                child: Text(l10n.catalogKm(option)),
              ),
          ],
          onSelected: (km) => catalog.setDistance(km == 0 ? null : km),
        ),
      ),
      if (catalog.privateOwner != null)
        (
          active: catalog.privateOnly,
          widget: _action(
            label: l10n.myPrivatePlaces,
            icon: Icons.lock_outline,
            selected: catalog.privateOnly,
            onTap: () {
              catalog.privateOnly = !catalog.privateOnly;
              catalog.update(catalog.filters);
            },
          ),
        ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      hitTestBehavior: HitTestBehavior.deferToChild,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 2),
      child: Row(
        spacing: 8,
        children: [
          _action(
            label: l10n.all,
            tooltip: all ? null : l10n.catalogClearFilters,
            icon: all ? Icons.grid_view_rounded : Icons.filter_alt_off_outlined,
            selected: all,
            onTap: () {
              if (all) return;
              catalog.privateOnly = false;
              catalog.update(
                catalog.filters.copyWith(
                  categories: {},
                  categoryGroups: {},
                  vibes: {},
                  budgets: {},
                  geography: allCatalogGeography,
                  topRated: false,
                  clearMinRating: true,
                  clearBrand: true,
                  clearLocation: true,
                ),
              );
            },
          ),
          // Pin active chips immediately after All so off-screen filters
          // (like Location, Vibes, Brand, or Distance) remain visible.
          for (final chip in chips)
            if (chip.active) chip.widget,
          for (final chip in chips)
            if (!chip.active) chip.widget,
          if (catalog.taxonomyFailed)
            _action(
              label: l10n.catalogRetryCategories,
              icon: Icons.refresh,
              onTap: () => catalog.loadDefinitions(force: true),
            ),
        ],
      ),
    );
  }

  String _label(String title, int count, [String? value]) => count == 0
      ? title
      : context.l10n.discoverFilterValue(title, value ?? context.l10n.n(count));

  Widget _action({
    Key? key,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    String? tooltip,
    bool selected = false,
    bool expandable = false,
  }) {
    final control = Material(
      key: key,
      color: Colors.transparent,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: _FilterPill(
          label: label,
          icon: icon,
          selected: selected,
          expandable: expandable,
        ),
      ),
    );
    return tooltip == null
        ? control
        : Tooltip(message: tooltip, child: control);
  }

  Widget _menu<T>({
    required Key key,
    required String title,
    required String label,
    required IconData icon,
    required bool selected,
    required List<PopupMenuEntry<T>> options,
    required ValueChanged<T> onSelected,
  }) => PopupMenuButton<T>(
    key: key,
    tooltip: title,
    position: PopupMenuPosition.under,
    color: context.palette.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Responsive.radiusMd),
    ),
    itemBuilder: (_) => options,
    onSelected: onSelected,
    child: _FilterPill(
      label: label,
      icon: icon,
      selected: selected,
      expandable: true,
    ),
  );
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.expandable,
  });

  final String label;
  final IconData icon;
  final bool selected, expandable;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final highContrast = MediaQuery.highContrastOf(context);
    final foreground = selected
        ? (highContrast ? palette.chipActiveText : AppPalette.gradientText)
        : palette.textSecondary;
    return Semantics(
      selected: selected,
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: selected
                ? (highContrast ? palette.chipActive : null)
                : palette.surface,
            gradient: selected && !highContrast
                ? AppPalette.selectedGradient
                : null,
            shape: StadiumBorder(
              side: BorderSide(
                color: selected
                    ? AppPalette.selectionHighlight
                    : palette.border,
              ),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38, maxWidth: 240),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(icon, size: 17, color: foreground),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.labelLarge?.copyWith(
                        color: foreground,
                      ),
                    ),
                  ),
                  if (expandable)
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 18,
                      color: foreground,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
