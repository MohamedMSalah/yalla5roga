import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/widgets/app_hero.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/place_cover_image.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_place_details_page.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_location.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/personal_locations_map.dart';

import 'outing_info_style.dart';

Future<void> openOutingVenue(
  BuildContext context,
  PlaceLocation location, {
  bool directions = true,
}) async {
  final launch = directions ? AppLauncher.openDirections : AppLauncher.openMaps;
  final opened = await launch(
    latitude: location.latitude,
    longitude: location.longitude,
    query: location.label,
  );
  if (!opened && context.mounted) {
    AppSnackBar.show(context.l10n.couldNotOpenLink);
  }
}

class OutingLocationSection extends StatefulWidget {
  const OutingLocationSection({
    super.key,
    required this.location,
    required this.canView,
    this.imageUrl = '',
    this.vibe = OutingVibe.food,
    this.thumbnailKey,
    this.heroTag,
    this.onDirections,
  });

  final PlaceLocation? location;
  final bool Function(BuildContext) canView;
  final String imageUrl;
  final OutingVibe vibe;
  final GlobalKey? thumbnailKey;
  final String? heroTag;
  final VoidCallback? onDirections;

  @override
  State<OutingLocationSection> createState() => _OutingLocationSectionState();
}

class _OutingLocationSectionState extends State<OutingLocationSection> {
  static const _distanceFreshness = Duration(minutes: 2);
  static const _thumbSize = 56.0;
  Timer? _distanceExpiry;
  late final Future<MapLocationFix?> _previous = const MapLocation()
      .previous()
      .then((fix) {
        if (fix?.timestamp case final time? when mounted) {
          final remaining = time
              .add(_distanceFreshness)
              .difference(DateTime.now());
          if (remaining > Duration.zero) {
            _distanceExpiry = Timer(remaining, () {
              if (mounted) setState(() {});
            });
          }
        }
        return fix;
      });

  @override
  void dispose() {
    _distanceExpiry?.cancel();
    super.dispose();
  }

  void _viewMap(PlaceLocation location) {
    if (!location.hasCoordinates) {
      openOutingVenue(context, location, directions: false);
      return;
    }
    final canView = widget.canView;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _OutingVenueMap(location: location, canView: canView),
      ),
    );
  }

  String _resolveImageUrl(BuildContext context, PlaceLocation location) {
    final supplied = widget.imageUrl.trim();
    if (supplied.isNotEmpty) return supplied;
    final placeId = location.placeId;
    if (placeId == null || placeId.isEmpty) return '';
    final cached = context.select(
      (DiscoverProvider? discover) =>
          discover?.findById(placeId)?.coverImageUrl.trim() ?? '',
    );
    return cached;
  }

  Widget _thumbnail(
    OutingInfoStyle style,
    PlaceLocation location,
    String resolvedImageUrl,
  ) {
    final radius = OutingInfoStyle.innerRadius;
    final Widget art;
    if (resolvedImageUrl.isNotEmpty || location.categoryId.isNotEmpty) {
      art = PlaceCoverImage(
        url: resolvedImageUrl,
        vibe: widget.vibe,
        categoryId: location.categoryId,
        width: _thumbSize,
        height: _thumbSize,
        radius: radius,
      );
    } else {
      art = Container(
        width: _thumbSize,
        height: _thumbSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: style.palette.brandSoft,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: style.palette.brandSoftBorder),
        ),
        child: Icon(
          Icons.place_rounded,
          size: 24,
          color: style.palette.brandStrong,
        ),
      );
    }

    final wrapped = widget.heroTag != null && resolvedImageUrl.isNotEmpty
        ? AppHero(
            tag: widget.heroTag,
            url: resolvedImageUrl,
            radius: radius,
            child: art,
          )
        : art;

    if (widget.thumbnailKey == null) return wrapped;
    return KeyedSubtree(key: widget.thumbnailKey, child: wrapped);
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final style = OutingInfoStyle(context);
    final l10n = context.l10n;

    if (location == null) {
      return OutingInfoPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.outingDestinationTitle,
                style: style.type(16, weight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: OutingInfoStyle.itemSpacing),
            Row(
              children: [
                const OutingIconBox(icon: Icons.place_outlined, size: 22),
                const SizedBox(width: OutingInfoStyle.itemSpacing),
                Expanded(
                  child: Text(
                    l10n.outingLocationPending,
                    style: style.type(14, color: style.secondary),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final placeId = location.placeId;
    final openDetails = placeId == null || placeId.isEmpty
        ? null
        : () => Get.to(() => DiscoverPlaceDetailsPage(placeId: placeId));
    final resolvedImageUrl = _resolveImageUrl(context, location);
    final directionsHandler = widget.onDirections;
    final canViewMap = location.hasCoordinates || location.label.isNotEmpty;

    final placeRow = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _thumbSize),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _thumbnail(style, location, resolvedImageUrl),
          const SizedBox(width: OutingInfoStyle.itemSpacing),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  location.name,
                  style: style.type(15, weight: FontWeight.w700),
                ),
                if (location.vicinity.isNotEmpty || location.hasCoordinates)
                  FutureBuilder<MapLocationFix?>(
                    future: location.hasCoordinates ? _previous : null,
                    builder: (context, snapshot) {
                      final fix = snapshot.data;
                      final point = fix?.point;
                      final timestamp = fix?.timestamp;
                      final accuracy = fix?.accuracy;
                      final km =
                          point != null &&
                              timestamp != null &&
                              accuracy != null &&
                              accuracy.isFinite &&
                              accuracy > 0 &&
                              accuracy <= 150 &&
                              DateTime.now().difference(timestamp).abs() <
                                  _distanceFreshness
                          ? const Distance().as(
                              LengthUnit.Kilometer,
                              point,
                              LatLng(location.latitude!, location.longitude!),
                            )
                          : null;
                      final distanceText =
                          km != null && km.isFinite
                              ? l10n.catalogDistanceLabel(km)
                              : null;
                      if (location.vicinity.isEmpty && distanceText == null) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (location.vicinity.isNotEmpty)
                              Text(
                                location.vicinity,
                                style: style.type(
                                  13,
                                  color: style.secondary,
                                ),
                              ),
                            if (distanceText != null)
                              Padding(
                                padding: EdgeInsets.only(
                                  top: location.vicinity.isNotEmpty ? 2 : 0,
                                ),
                                child: Text(
                                  distanceText,
                                  style: style.type(
                                    12.5,
                                    color: style.muted,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          if (openDetails != null) ...[
            const SizedBox(width: OutingInfoStyle.compactSpacing),
            Icon(Icons.chevron_right_rounded, size: 20, color: style.muted),
          ],
        ],
      ),
    );

    return OutingInfoPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.outingDestinationTitle,
              style: style.type(16, weight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: OutingInfoStyle.itemSpacing),
          if (openDetails != null)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: openDetails,
                borderRadius: BorderRadius.circular(
                  OutingInfoStyle.innerRadius,
                ),
                child: placeRow,
              ),
            )
          else
            placeRow,
          if (canViewMap || directionsHandler != null) ...[
            const SizedBox(height: OutingInfoStyle.itemSpacing),
            LayoutBuilder(
              builder: (context, limits) {
                final stacked =
                    limits.maxWidth < 250 ||
                    MediaQuery.textScalerOf(context).scale(14) > 22;
                final shape = RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    OutingInfoStyle.buttonRadius,
                  ),
                );
                final textStyle = style.type(
                  14,
                  weight: FontWeight.w600,
                  height: 1.2,
                );
                const padding = EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                );

                final viewMapButton = OutlinedButton.icon(
                  onPressed: canViewMap ? () => _viewMap(location) : null,
                  icon: const Icon(
                    Icons.map_outlined,
                    size: OutingInfoStyle.buttonIconSize,
                  ),
                  label: Text(
                    l10n.outingViewMap,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: style.text,
                    backgroundColor: style.control,
                    side: BorderSide(color: style.border),
                    shape: shape,
                    padding: padding,
                    minimumSize: const Size(0, OutingInfoStyle.buttonMinHeight),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    textStyle: textStyle,
                  ),
                );

                final directionsButton = FilledButton.icon(
                  onPressed: directionsHandler,
                  icon: const Icon(
                    Icons.directions_rounded,
                    size: OutingInfoStyle.buttonIconSize,
                  ),
                  label: Text(
                    l10n.outingDirections,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    foregroundColor: style.palette.brandStrong,
                    backgroundColor: style.palette.brandSoft,
                    disabledForegroundColor: style.muted,
                    disabledBackgroundColor: style.surfaceMuted,
                    elevation: 0,
                    shape: shape.copyWith(
                      side: BorderSide(
                        color: directionsHandler == null
                            ? style.border
                            : style.palette.brandSoftBorder,
                      ),
                    ),
                    padding: padding,
                    minimumSize: const Size(0, OutingInfoStyle.buttonMinHeight),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    textStyle: textStyle,
                  ),
                );

                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      viewMapButton,
                      const SizedBox(height: OutingInfoStyle.compactSpacing),
                      directionsButton,
                    ],
                  );
                }

                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: viewMapButton),
                      const SizedBox(width: OutingInfoStyle.itemSpacing),
                      Expanded(child: directionsButton),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _OutingVenueMap extends StatefulWidget {
  const _OutingVenueMap({required this.location, required this.canView});
  final PlaceLocation location;
  final bool Function(BuildContext) canView;

  @override
  State<_OutingVenueMap> createState() => _OutingVenueMapState();
}

class _OutingVenueMapState extends State<_OutingVenueMap> {
  final _controller = YallaMapController();
  late final _location = widget.location;
  late final _places = [
    Place(
      id: _location.placeId?.isNotEmpty == true ? _location.placeId! : 'venue',
      name: _location.name,
      area: _location.area,
      categoryId: _location.categoryId,
      latitude: _location.latitude,
      longitude: _location.longitude,
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.canView(context)) {
      return Scaffold(
        appBar: AppPageBar(title: context.l10n.outingViewMap),
        body: Center(child: Text(context.l10n.dataLoadFailed)),
      );
    }
    return Scaffold(
      appBar: AppPageBar(title: _location.name),
      body: PersonalLocationsMap(
        controller: _controller,
        builder: (context, markers, onTap) => YallaMapView(
          controller: _controller,
          personalLocations: markers,
          onPersonalLocationTap: onTap,
          center: LatLng(_location.latitude!, _location.longitude!),
          zoom: 15,
          places: _places,
          controlsTop: 0,
        ),
      ),
    );
  }
}
