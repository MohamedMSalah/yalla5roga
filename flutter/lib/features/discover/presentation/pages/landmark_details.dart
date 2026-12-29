import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:yalla_5roga/core/places/place.dart';
import 'package:yalla_5roga/core/widgets/landmark_sheet.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_place_details_page.dart';

/// Route by canonical identity, never by proximity or the current search.
Future<void> openLandmarkDetails(
  BuildContext context,
  DiscoveryAtlas atlas,
  Landmark site, {
  LatLng? origin,
  SuggestedPlace? initialPlace,
  ValueChanged<Place>? onDestination,
}) async {
  FocusScope.of(context).unfocus();
  final id = site.placeId;
  if (id == null) {
    final reference = onDestination == null
        ? null
        : landmarkPoint(context, atlas, site);
    await showLandmark(
      context,
      atlas,
      site,
      origin: origin,
      directions: true,
      destination: reference == null
          ? null
          : (_) => onDestination?.call(reference),
    );
    return;
  }
  final chosen = await Get.to<SuggestedPlace>(
    () => DiscoverPlaceDetailsPage(
      placeId: id,
      initialPlace: initialPlace?.id == id ? initialPlace : null,
      originLatitude: origin?.latitude,
      originLongitude: origin?.longitude,
      selectDestination: onDestination != null,
    ),
  );
  if (!context.mounted || chosen == null || chosen.id != id) return;
  onDestination?.call(chosen.toOutingPlace());
}

/// Reference sites are named map points, with no catalog venue identity.
Place landmarkPoint(BuildContext context, DiscoveryAtlas atlas, Landmark site) {
  final language = Localizations.localeOf(context).languageCode;
  return Place(
    name: site.label(language),
    nameAr: site.ar,
    nameEn: site.en,
    area: atlas.contextFor(site, language),
    latitude: site.point.latitude,
    longitude: site.point.longitude,
    vibe: OutingVibe.outdoor,
  );
}
