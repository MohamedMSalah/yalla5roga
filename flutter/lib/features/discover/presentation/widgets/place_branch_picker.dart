import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_cover_image.dart';

/// Same branch query/cache/provider as Discover; choosing returns a physical ID.
Future<SuggestedPlace?> pickPlaceBranch(
  BuildContext context,
  Place current, {
  double? latitude,
  double? longitude,
}) {
  final repository = context.read<DiscoverProvider>().repository;
  return AppBottomSheet.show<SuggestedPlace>(
    context: context,
    builder: (context) => ChangeNotifierProvider(
      create: (_) => PlaceCatalogProvider(repository)
        ..update(
          PlaceFilters(
            brandId: current.brandId,
            latitude: latitude,
            longitude: longitude,
          ),
        ),
      child: _BranchList(current: current),
    ),
  );
}

class PlaceBranchList extends StatelessWidget {
  const PlaceBranchList({
    super.key,
    required this.current,
    required this.onSelected,
    this.onMap,
    this.latitude,
    this.longitude,
  });
  final Place current;
  final ValueChanged<SuggestedPlace> onSelected;
  final VoidCallback? onMap;
  final double? latitude, longitude;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) =>
        PlaceCatalogProvider(context.read<DiscoverProvider>().repository)
          ..update(
            PlaceFilters(
              brandId: current.brandId,
              latitude: latitude,
              longitude: longitude,
            ),
          ),
    child: _BranchList(
      current: current,
      embedded: true,
      onSelected: onSelected,
      onMap: onMap,
    ),
  );
}

class _BranchList extends StatelessWidget {
  const _BranchList({
    required this.current,
    this.embedded = false,
    this.onSelected,
    this.onMap,
  });
  final bool embedded;
  final ValueChanged<SuggestedPlace>? onSelected;
  final VoidCallback? onMap;
  final Place current;
  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<PlaceCatalogProvider>();
    final l10n = context.l10n;
    return SizedBox(
      height: embedded ? null : MediaQuery.sizeOf(context).height * .65,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!embedded) ...[
            Text(l10n.chooseBranch, style: context.texts.titleLarge),
            Text(current.brandName, style: context.texts.titleMedium),
          ],
          if (embedded && current.branchCount > 5)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: TextField(
                controller: catalog.searchController,
                onChanged: (value) => unawaited(
                  catalog.update(
                    catalog.filters.copyWith(search: value),
                    debounce: true,
                  ),
                ),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l10n.discoverSearchHint,
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              key: PageStorageKey('place-branches-${current.id}'),
              padding: embedded
                  ? const EdgeInsets.symmetric(horizontal: 8, vertical: 12)
                  : null,
              itemCount:
                  catalog.places.length +
                  1 +
                  (embedded && onMap != null ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == catalog.places.length + 1) {
                  return Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: OutlinedButton.icon(
                      onPressed: onMap,
                      icon: const Icon(Icons.map_outlined),
                      label: Text(l10n.placeViewAllBranchesOnMap),
                    ),
                  );
                }
                if (index == catalog.places.length) {
                  if (catalog.loading) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (catalog.error != null) {
                    return TextButton(
                      onPressed: () => catalog.load(force: true),
                      child: Text(l10n.catalogRetry),
                    );
                  }
                  if (catalog.hasMore) {
                    return TextButton(
                      onPressed: () => catalog.load(more: true),
                      child: Text(l10n.catalogMore),
                    );
                  }
                  if (catalog.places.isEmpty) return Text(l10n.noPlaces);
                  return const SizedBox.shrink();
                }
                final branch = catalog.places[index];
                final selected = branch.id == current.id;
                final location = [
                  branch.localizedArea(l10n),
                  branch.localizedGovernorate(l10n),
                ].where((part) => part.isNotEmpty).join(' · ');
                final card = ListTile(
                  selected: branch.id == current.id,
                  minVerticalPadding: embedded ? 12 : 8,
                  leading: embedded
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadii.small),
                          child: PlaceCoverImage.fromSuggested(
                            place: branch,
                            width: 70,
                            height: 70,
                          ),
                        )
                      : null,
                  title: Text(
                    embedded
                        ? (branch.branchName.isEmpty
                              ? branch.localizedName(l10n)
                              : branch.branchName)
                        : (branch.branchLabel.isEmpty
                              ? branch.localizedName(l10n)
                              : branch.branchLabel),
                    style: embedded
                        ? context.texts.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          )
                        : null,
                  ),
                  subtitle: embedded
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (location.isNotEmpty) Text(location),
                            if (branch.address.isNotEmpty)
                              Text(
                                branch.address,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            if (branch.openingHours.isNotEmpty)
                              Text(branch.openingHours),
                            if (branch.ratingStatistics?.averageRating
                                case final rating?)
                              Text('★ ${rating.toStringAsFixed(1)}'),
                            if (branch.distanceKm != null)
                              Text(
                                l10n.catalogDistanceLabel(branch.distanceKm!),
                              ),
                          ],
                        )
                      : branch.distanceKm == null
                      ? null
                      : Text(l10n.catalogDistanceLabel(branch.distanceKm!)),
                  trailing: branch.id == current.id
                      ? const Icon(Icons.check)
                      : Icon(
                          embedded ? Icons.chevron_right : Icons.place_outlined,
                        ),
                  onTap: branch.latitude == null || branch.longitude == null
                      ? null
                      : () {
                          if (onSelected != null) {
                            onSelected!(branch);
                          } else {
                            Navigator.of(context).pop(branch);
                          }
                        },
                );
                return embedded
                    ? Card(
                        color: selected
                            ? context.palette.brandSoft
                            : context.palette.surface,
                        child: card,
                      )
                    : card;
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Data and callbacks only; reusable in Discover, details and outing creation.
class PlaceBranchesButton extends StatelessWidget {
  const PlaceBranchesButton({
    super.key,
    required this.count,
    required this.onPressed,
  });
  final int count;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    onPressed: onPressed,
    icon: const Icon(Icons.storefront_outlined),
    label: Text(
      '${context.l10n.multipleBranches} · ${context.l10n.viewOtherBranches(count - 1)}',
    ),
  );
}
