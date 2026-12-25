import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/maps/yalla_map_markers.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';
import 'package:yalla_5roga/core/theme/place_category_style.dart';
import 'package:yalla_5roga/core/places/place.dart';
import 'package:yalla_5roga/core/places/outing_vibe.dart';

/// Place cover: API image when present, otherwise a clear category icon.
class PlaceCoverImage extends StatelessWidget {
  const PlaceCoverImage({
    super.key,
    required this.url,
    required this.vibe,
    this.categoryId = '',
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.radius,
    this.fade = true,
    this.placeholderAlignment = Alignment.center,
  });

  PlaceCoverImage.fromOutingPlace({
    super.key,
    required Place place,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.radius,
    this.fade = true,
    this.placeholderAlignment = Alignment.center,
  }) : url = place.imageUrl,
       vibe = place.vibe,
       categoryId = place.categoryId;

  final String url, categoryId;
  final OutingVibe vibe;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double? radius;
  final bool fade;
  final AlignmentGeometry placeholderAlignment;

  @override
  Widget build(BuildContext context) {
    return AppNetworkImage(
      url: url,
      width: width,
      height: height,
      fit: fit,
      radius: radius,
      placeholder: categoryId.isNotEmpty
          ? ColoredBox(
              color: vibe.softBackground,
              child: Align(
                alignment: placeholderAlignment,
                child: Image.asset(
                  '${YallaMapMarkers.assetPath}/${YallaMapMarkers.assetId(categoryId)}.png',
                  width: 32,
                  height: 32,
                ),
              ),
            )
          : placeholderAlignment != Alignment.center
          ? ColoredBox(
              color: vibe.softBackground,
              child: Align(
                alignment: placeholderAlignment,
                child: Icon(vibe.icon, color: vibe.accent, size: 32),
              ),
            )
          : null,
      placeholderIcon: vibe.icon,
      placeholderColor: vibe.softBackground,
      placeholderIconColor: vibe.accent,
      fade: fade,
    );
  }
}
