import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/full_screen_photo_gallery.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/core/widgets/place_cover_image.dart';

class PlaceGalleryThumbnails extends StatelessWidget {
  const PlaceGalleryThumbnails({
    super.key,
    required this.place,
    required this.gallery,
    required this.photoIndex,
    required this.photos,
  });

  final SuggestedPlace place;
  final List<DiscoverPlaceImage> gallery;
  final int photoIndex;
  final PageController photos;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: gallery.length > 5 ? 5 : gallery.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          final remaining = gallery.length - 5;
          final overflow = remaining > 0 && index == 4;
          return InkWell(
            key: ValueKey('place-thumbnail-$index'),
            onTap: overflow
                ? () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FullScreenPhotoGallery(
                        title: place.localizedName(l10n),
                        images: gallery.map((image) => image.imageUrl).toList(),
                        captions: gallery
                            .map((image) => image.caption)
                            .toList(),
                        initialIndex: index,
                      ),
                    ),
                  )
                : () => photos.animateToPage(
                    index,
                    duration: AppMotion.of(context, AppMotion.standard),
                    curve: Curves.easeOutCubic,
                  ),
            borderRadius: BorderRadius.circular(AppRadii.small),
            child: Container(
              width: 68,
              height: 68,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.small),
                border: Border.all(
                  color: photoIndex == index ? palette.brand : palette.border,
                  width: photoIndex == index ? 2 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.small),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PlaceCoverImage(
                      url: gallery[index].imageUrl,
                      vibe: place.vibe,
                      categoryId: place.categoryId,
                    ),
                    if (overflow)
                      ColoredBox(
                        color: palette.surface.withValues(alpha: .72),
                        child: Center(
                          child: Text(
                            '+${l10n.n(remaining)}',
                            style: context.texts.titleMedium,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
