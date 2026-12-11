import 'package:flutter/material.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/ratings_summary_widget.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_catalog_filters.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/core/theme/place_category_style.dart';
import 'package:yalla_5roga/core/widgets/place_cover_image.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/save_place_button.dart';

class DiscoverPlaceCard extends StatelessWidget {
  const DiscoverPlaceCard({
    super.key,
    required this.place,
    required this.category,
    required this.vibes,
    required this.selected,
    required this.onSelect,
    required this.onDetails,
    required this.onCreate,
    this.distanceKm,
    this.onBranches,
    this.outsideViewport = false,
  });

  final SuggestedPlace place;
  final CatalogDefinition? category;
  final String vibes;
  final double? distanceKm;
  final bool selected;
  final bool outsideViewport;
  final VoidCallback? onBranches;
  final VoidCallback onSelect, onDetails, onCreate;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: BorderSide(
        color: selected ? palette.brandSoftBorder : palette.border,
      ),
    );
    final label =
        category?.label(l10n.locale.languageCode) ??
        l10n.vibeLabel(place.vibe.name);
    final locality = place.branchLabel.isNotEmpty
        ? place.branchLabel
        : place.localizedArea(l10n);
    final group = category == null ? '' : l10n.catalogGroup(category!.group);
    final secondary = group.isNotEmpty && group != label ? group : vibes;
    final distance = distanceKm == null
        ? null
        : l10n.catalogDistanceLabel(distanceKm!);
    final metadataStyle = context.texts.bodySmall?.copyWith(
      color: palette.textSecondary,
    );

    return Semantics(
      selected: selected,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          shadows: AppShadows.floating(palette.shadow),
        ),
        child: Material(
          color: palette.surface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onSelect,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(10, 10, 10, 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final imageSize = (constraints.maxWidth * .24).clamp(
                        48.0,
                        88.0,
                      );
                      return Row(
                        spacing: 10,
                        children: [
                          SizedBox.square(
                            dimension: imageSize,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                PlaceCoverImage(
                                  url: place.coverImageUrl,
                                  vibe: place.vibe,
                                  categoryId: place.categoryId,
                                  radius: 16,
                                  width: imageSize,
                                  height: imageSize,
                                ),
                                if (!place.id.startsWith('private:'))
                                  PositionedDirectional(
                                    top: 0,
                                    end: 0,
                                    child: SavePlaceButton(
                                      place: place,
                                      photoOverlay: true,
                                      heart: true,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                if (label.isNotEmpty)
                                  DecoratedBox(
                                    decoration: ShapeDecoration(
                                      color: palette.brandSoft,
                                      shape: const StadiumBorder(),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        spacing: 5,
                                        children: [
                                          Icon(
                                            category == null
                                                ? place.vibe.icon
                                                : catalogIcon(
                                                    category!.icon,
                                                    false,
                                                  ),
                                            size: 14,
                                            color: palette.brandStrong,
                                          ),
                                          Flexible(
                                            child: Text(
                                              label,
                                              style: context.texts.labelSmall
                                                  ?.copyWith(
                                                    color: palette.brandStrong,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                Text(
                                  place.localizedName(l10n),
                                  style: context.texts.titleLarge?.copyWith(
                                    fontSize: 18,
                                    height: 1.13,
                                    fontWeight: FontWeight.w800,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      RatingsSummaryWidget(
                        placeId: place.id,
                        statistics: place.ratingStatistics,
                        compact: true,
                      ),
                      if (distance != null)
                        Text(distance, style: metadataStyle),
                      if (outsideViewport)
                        Text(l10n.discoverOutsideMap, style: metadataStyle),
                      if (secondary.isNotEmpty &&
                          secondary != label &&
                          secondary != locality)
                        Text(secondary, style: metadataStyle),
                    ],
                  ),
                  if (locality.isNotEmpty && locality != label)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 16,
                            color: palette.textSecondary,
                          ),
                          Expanded(child: Text(locality, style: metadataStyle)),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: palette.border.withValues(alpha: .65),
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          runSpacing: 2,
                          children: [
                            if (selected)
                              TextButton(
                                onPressed: onCreate,
                                style: TextButton.styleFrom(
                                  foregroundColor: palette.brandStrong,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                child: Text(
                                  l10n.discoverCreateOutingHere,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            if (place.branchCount > 1 && onBranches != null)
                              IconButton(
                                tooltip: l10n.chooseBranch,
                                onPressed: onBranches,
                                color: palette.textSecondary,
                                icon: const Icon(Icons.account_tree_outlined),
                              ),
                            _ViewDetailsButton(onPressed: onDetails),
                          ],
                        ),
                      ),
                    ),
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

class _ViewDetailsButton extends StatelessWidget {
  const _ViewDetailsButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final highContrast = MediaQuery.highContrastOf(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: highContrast ? palette.chipActive : null,
        gradient: highContrast ? null : AppPalette.actionGradient,
        shape: const StadiumBorder(
          side: BorderSide(color: AppPalette.selectionHighlight),
        ),
      ),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: highContrast
              ? palette.chipActiveText
              : AppPalette.gradientText,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsetsDirectional.fromSTEB(15, 8, 10, 8),
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Flexible(
              child: Text(
                context.l10n.discoverViewDetails,
                textAlign: TextAlign.center,
              ),
            ),
            Icon(
              Directionality.of(context) == TextDirection.ltr
                  ? Icons.chevron_right
                  : Icons.chevron_left,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}
