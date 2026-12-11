import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_place_gallery.dart';

class OutingInfoGallery extends StatefulWidget {
  const OutingInfoGallery({
    super.key,
    required this.placeId,
    required this.outing,
    required this.coverUrl,
    required this.optionImages,
    required this.heroCover,
    required this.canView,
  });

  final String? placeId;
  final Outing outing;
  final String coverUrl;
  final List<String> optionImages;
  final bool Function(BuildContext) canView;
  final Widget Function(Outing outing, String url, double height) heroCover;

  @override
  State<OutingInfoGallery> createState() => _OutingInfoGalleryState();
}

class _OutingInfoGalleryState extends State<OutingInfoGallery> {
  late final SuggestedPlace? _cached;
  Future<SuggestedPlace?>? _details;

  @override
  void initState() {
    super.initState();
    final discover = context.read<DiscoverProvider>();
    final id = widget.placeId;
    _cached = id == null ? null : discover.findById(id);
    if (id != null && id.isNotEmpty && (_cached?.images.length ?? 0) < 2) {
      _details = discover.repository
          .getPlace(id)
          .then((result) => result.fold((_) => null, (place) => place));
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final height = (limits.maxWidth / 3).clamp(100.0, 185.0);
      return FutureBuilder<SuggestedPlace?>(
        future: _details,
        builder: (context, snapshot) {
          final place = snapshot.data ?? _cached;
          final images = <String>{
            widget.coverUrl.trim(),
            if (place != null) place.coverImageUrl.trim(),
            if (place != null)
              for (final image in place.images) image.imageUrl.trim(),
            ...widget.optionImages,
          }..removeWhere((url) => url.isEmpty);
          return OutingPlaceGallery(
            art: widget.outing.occasion.coverArt,
            images: images.toList(growable: false),
            height: height,
            canViewFullscreen: widget.canView,
            border: OutingInfoStyle(context).border,
            firstPhoto: widget.heroCover(
              widget.outing,
              images.firstOrNull ?? '',
              height,
            ),
          );
        },
      );
    },
  );
}
