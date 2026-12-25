import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_hero.dart';
import 'package:yalla_5roga/core/widgets/full_screen_photo_gallery.dart';
import 'package:yalla_5roga/features/discover/data/place_share_link.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/core/widgets/place_cover_image.dart';

class PlaceGalleryHeader extends StatelessWidget {
  const PlaceGalleryHeader({
    super.key,
    required this.place,
    required this.gallery,
    required this.coverIndex,
    required this.photoIndex,
    required this.photos,
    required this.coverHeroTag,
    required this.onPhotoChanged,
  });

  final SuggestedPlace place;
  final List<DiscoverPlaceImage> gallery;
  final int coverIndex;
  final int photoIndex;
  final PageController photos;
  final String? coverHeroTag;
  final ValueChanged<int> onPhotoChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final surface = palette.surface;
    final shareLink = PlaceShareLink.forPlace(place.id);
    return SliverAppBar(
      pinned: true,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(AppRadii.card),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      expandedHeight: (MediaQuery.sizeOf(context).height * .38).clamp(
        240.0,
        400.0,
      ),
      leading: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: Material(
          color: surface,
          shape: const CircleBorder(),
          child: const BackButton(),
        ),
      ),
      actions: [
        if (shareLink != null)
          SafeArea(
            top: false,
            bottom: false,
            minimum: EdgeInsetsDirectional.only(end: AppSpacing.sm)
                .resolve(Directionality.of(context)),
            child: Builder(
              builder: (buttonContext) => IconButton.filledTonal(
                tooltip: l10n.share,
                icon: const Icon(Icons.ios_share_outlined),
                onPressed: () async {
                  final box = buttonContext.findRenderObject() as RenderBox?;
                  await SharePlus.instance.share(
                    ShareParams(
                      uri: shareLink,
                      title: place.localizedName(l10n),
                      sharePositionOrigin: box == null
                          ? null
                          : box.localToGlobal(Offset.zero) & box.size,
                    ),
                  );
                },
              ),
            ),
          ),
      ],
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final collapsed =
              constraints.maxHeight <=
              MediaQuery.paddingOf(context).top + kToolbarHeight + 32;
          return FlexibleSpaceBar(
            titlePadding: const EdgeInsetsDirectional.only(
              start: 72,
              end: 24,
              bottom: 16,
            ),
            title: collapsed
                ? Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.small),
                        child: PlaceCoverImage(
                          url: place.coverImageUrl,
                          vibe: place.vibe,
                          width: 36,
                          height: 36,
                          fade: false,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.compact),
                      Expanded(
                        child: Text(
                          place.localizedName(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.titleMedium?.copyWith(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  )
                : null,
            background: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: photos,
                  itemCount: gallery.length,
                  onPageChanged: onPhotoChanged,
                  itemBuilder: (context, index) => GestureDetector(
                    onTap: gallery[index].imageUrl.isEmpty
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => FullScreenPhotoGallery(
                                title: place.localizedName(l10n),
                                images: gallery
                                    .map((image) => image.imageUrl)
                                    .toList(),
                                captions: gallery
                                    .map((image) => image.caption)
                                    .toList(),
                                initialIndex: index,
                              ),
                            ),
                          ),
                    child: AppHero(
                      tag: index == coverIndex ? coverHeroTag : null,
                      url: gallery[index].imageUrl,
                      radius: 0,
                      child: PlaceCoverImage(
                        url: gallery[index].imageUrl,
                        vibe: place.vibe,
                        categoryId: place.categoryId,
                        width: double.infinity,
                        height: double.infinity,
                        fade: false,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: MediaQuery.paddingOf(context).top + 60,
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x990D0A16), Colors.transparent],
                        ),
                      ),
                    ),
                  ),
                ),
                if (gallery.length > 1)
                  PositionedDirectional(
                    end: AppSpacing.md,
                    bottom: AppSpacing.xxl,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Text(
                          '${l10n.n((photoIndex + 1).clamp(1, gallery.length))} / ${l10n.n(gallery.length)}',
                          style: context.texts.labelMedium,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
