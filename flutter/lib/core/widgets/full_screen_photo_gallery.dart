import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';

/// Loads only the visible photo, while the shared image widget owns disk caching.
class FullScreenPhotoGallery extends StatefulWidget {
  const FullScreenPhotoGallery({
    super.key,
    required this.title,
    required this.images,
    required this.initialIndex,
    this.captions,
  });

  final String title;
  final List<String> images;
  final List<String?>? captions;
  final int initialIndex;

  @override
  State<FullScreenPhotoGallery> createState() => _FullScreenPhotoGalleryState();
}

class _FullScreenPhotoGalleryState extends State<FullScreenPhotoGallery> {
  late final PageController _pages = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final caption = widget.captions != null && _index < widget.captions!.length
        ? widget.captions![_index]
        : null;
    return Scaffold(
      backgroundColor: palette.surface,
      appBar: AppBar(
        backgroundColor: palette.surface,
        title: Text(widget.title),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
              child: Text(
                '${context.l10n.n(_index + 1)} / ${context.l10n.n(widget.images.length)}',
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: widget.images.length,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (context, index) => InteractiveViewer(
                  key: ValueKey(widget.images[index]),
                  minScale: 1,
                  maxScale: 4,
                  child: Center(
                    child: AppNetworkImage(
                      url: widget.images[index],
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
            if (caption != null && caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(caption, textAlign: TextAlign.center),
              ),
          ],
        ),
      ),
    );
  }
}
