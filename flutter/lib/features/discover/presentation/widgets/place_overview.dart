import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/place_catalog_attribution.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/ratings_summary_widget.dart';

class PlaceOverview extends StatefulWidget {
  const PlaceOverview({
    super.key,
    required this.place,
    required this.taxonomy,
    this.extra,
  });
  final SuggestedPlace place;
  final PlaceCatalogProvider taxonomy;
  final Widget? extra;

  @override
  State<PlaceOverview> createState() => _PlaceOverviewState();
}

class _PlaceOverviewState extends State<PlaceOverview> {
  final YallaMapController _map = YallaMapController();
  bool _descriptionExpanded = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  IconData _vibeIcon(String id) {
    if (id.contains('group') || id.contains('family')) {
      return Icons.groups_outlined;
    }
    if (id.contains('outdoor') || id.contains('garden')) {
      return Icons.park_outlined;
    }
    if (id.contains('romantic')) return Icons.favorite_outline;
    if (id.contains('quiet')) return Icons.volume_off_outlined;
    if (id.contains('study')) return Icons.menu_book_outlined;
    if (id.contains('coffee')) return Icons.coffee_outlined;
    if (id.contains('entertainment')) return Icons.celebration_outlined;
    return Icons.auto_awesome_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    final l10n = context.l10n;
    final palette = context.palette;
    final description = place.localizedDescription(l10n).trim();
    final hasPin = place.latitude != null && place.longitude != null;
    return ListView(
      key: PageStorageKey('place-overview-${place.id}'),
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        if (widget.extra case final extra?) ...[
          extra,
          const SizedBox(height: AppSpacing.lg),
        ],
        RatingsSummaryWidget(
          placeId: place.id,
          statistics: place.ratingStatistics,
        ),
        if (place.vibeIds.isNotEmpty)
          ListenableBuilder(
            listenable: widget.taxonomy,
            builder: (context, _) {
              final available = {
                for (final vibe in widget.taxonomy.vibes) vibe.id: vibe,
              };
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final id in place.vibeIds)
                    if (available[id] case final definition?)
                      Chip(
                        avatar: Icon(
                          _vibeIcon(id),
                          size: 18,
                          color: palette.brandStrong,
                        ),
                        label: Text(definition.label(l10n.locale.languageCode)),
                      ),
                ],
              );
            },
          ),
        const SizedBox(height: AppSpacing.lg),
        if (description.isNotEmpty) ...[
          Text(
            description,
            maxLines: _descriptionExpanded ? null : 3,
            overflow: _descriptionExpanded ? null : TextOverflow.ellipsis,
            style: context.texts.bodyLarge?.copyWith(
              height: 1.6,
              color: palette.textSecondary,
            ),
          ),
          if (description.length > 150)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => setState(
                  () => _descriptionExpanded = !_descriptionExpanded,
                ),
                child: Text(
                  _descriptionExpanded
                      ? l10n.placeReadLess
                      : l10n.placeReadMore,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.xl),
        ],
        if (place.address.isNotEmpty || place.area.isNotEmpty)
          _PlaceInfoRow(
            icon: Icons.location_on_outlined,
            gradient: AppPalette.actionGradient,
            text: place.address.isEmpty
                ? [
                    place.localizedArea(l10n),
                    place.localizedGovernorate(l10n),
                  ].where((part) => part.isNotEmpty).join(' · ')
                : place.address,
          ),
        if (place.openingHours.isNotEmpty)
          _PlaceInfoRow(
            icon: Icons.schedule_outlined,
            gradient: AppPalette.tealGlowGradient,
            text: place.openingHours,
          ),
        if (place.distanceKm != null)
          _PlaceInfoRow(
            icon: Icons.near_me_outlined,
            gradient: AppPalette.tealGlowGradient,
            text: l10n.catalogDistanceLabel(place.distanceKm!),
          ),
        if (place.priceMin != null || place.priceMax != null)
          _PlaceInfoRow(
            icon: Icons.payments_outlined,
            gradient: AppPalette.indigoGradient,
            text: [
              if (place.priceMin != null)
                l10n.formatPrice(place.priceMin!, place.currency),
              if (place.priceMax != null)
                l10n.formatPrice(place.priceMax!, place.currency),
            ].join(' – '),
          ),
        if (place.phone.isNotEmpty)
          _PlaceInfoRow(
            icon: Icons.call_outlined,
            gradient: AppPalette.indigoGradient,
            text: place.phone,
            onTap: () => AppLauncher.open('tel:${place.phone}'),
          ),
        if (place.website.isNotEmpty)
          _PlaceInfoRow(
            icon: Icons.language_outlined,
            gradient: AppPalette.indigoGradient,
            text: l10n.placeWebsite,
            onTap: () => AppLauncher.open(place.website),
          ),
        if (place.prices.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text(
            l10n.prices,
            style: context.texts.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final price in place.prices)
            _PlaceValueRow(
              label: l10n.discoverPriceLabel(price.labelKey),
              value: l10n.formatPrice(price.amount, price.currency),
            ),
        ],
        if (place.hours.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text(
            l10n.workingHours,
            style: context.texts.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final hour in place.hours)
            _PlaceValueRow(
              label: l10n.weekdayLabel(hour.day.name),
              value: hour.isClosed
                  ? l10n.closed
                  : '${l10n.formatClock(hour.opensAt ?? '')} – ${l10n.formatClock(hour.closesAt ?? '')}',
            ),
        ],
        if (hasPin) ...[
          const SizedBox(height: AppSpacing.xl),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.card),
            child: SizedBox(
              height: 190,
              child: YallaMapView(
                controller: _map,
                center: LatLng(place.latitude!, place.longitude!),
                zoom: 15,
                places: [place.toOutingPlace()],
                selection: YallaMapPlaceSelection(
                  focusedId: place.id,
                  selected: [place.toOutingPlace()],
                ),
                customControls: true,
                showLocationButton: false,
                interactive: false,
              ),
            ),
          ),
        ],
        if (place.source == 'osm' || place.source == 'overture') ...[
          const SizedBox(height: AppSpacing.xl),
          const PlaceCatalogAttribution(),
        ],
      ],
    );
  }
}

class _PlaceInfoRow extends StatelessWidget {
  const _PlaceInfoRow({
    required this.icon,
    required this.text,
    this.gradient,
    this.onTap,
  });
  final IconData icon;
  final String text;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: p.isDark ? const Color(0xFF1F193B) : p.surfaceMuted,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: p.isDark ? Colors.white.withValues(alpha: 0.10) : p.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: gradient ?? AppPalette.actionGradient,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 19, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: context.texts.bodyMedium?.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaceValueRow extends StatelessWidget {
  const _PlaceValueRow({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: [
        Text(label, style: context.texts.bodyMedium),
        Text(
          value,
          style: context.texts.bodyMedium?.copyWith(
            color: context.palette.brandStrong,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
