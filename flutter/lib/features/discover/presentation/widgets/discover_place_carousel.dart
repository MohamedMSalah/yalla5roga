import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_branch_picker.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_place_card.dart';

class DiscoverPlaceCarousel extends StatefulWidget {
  const DiscoverPlaceCarousel({
    super.key,
    required this.catalog,
    required this.onDetails,
    required this.onCreate,
  });
  final DiscoverMapProvider catalog;
  final ValueChanged<SuggestedPlace> onDetails, onCreate;
  @override
  State<DiscoverPlaceCarousel> createState() => _DiscoverPlaceCarouselState();
}

class _DiscoverPlaceCarouselState extends State<DiscoverPlaceCarousel> {
  final _pages = PageController(viewportFraction: .92);
  final _cardHeights = <String, double>{};
  int _pageIndex = 0;
  String? _scrollTarget;
  String? _centeredId;
  String? _criteria;
  bool _dragging = false;
  int _scrollRevision = 0;

  @override
  void initState() {
    super.initState();
    final initialIndex = widget.catalog.cardPlaces.indexWhere(
      (place) => place.id == widget.catalog.selectedPlaceId,
    );
    _pageIndex = math.max(0, initialIndex);
    _syncSelection();
  }

  @override
  void didUpdateWidget(covariant DiscoverPlaceCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSelection();
  }

  void _syncSelection() {
    final catalog = widget.catalog;
    final next =
        '${catalog.privateOnly}:${catalog.filters.copyWith(clearBounds: true, clearRankingLocation: true, pageSize: 1).key(0)}';
    final changed = _criteria != null && _criteria != next;
    _criteria = next;
    final selected = catalog.selectedPlaceId;
    final index = catalog.cardPlaces.indexWhere(
      (place) => place.id == selected,
    );
    if (index < 0) {
      if (changed) {
        _scrollRevision++;
        _scrollTarget = null;
        _centeredId = null;
        _dragging = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              _pages.hasClients &&
              _criteria == next &&
              widget.catalog.selectedPlaceId == null) {
            _pages.jumpToPage(0);
          }
        });
      }
      return;
    }
    // A swipe already owns snapping. Do not start another scroll animation
    // while its final scroll notification updates the shared selection.
    if (selected == _centeredId &&
        _pages.hasClients &&
        _pages.page?.round() == index) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus(selected!));
  }

  Future<void> _focus(String id) async {
    if (!mounted ||
        !_pages.hasClients ||
        _scrollTarget == id ||
        widget.catalog.selectedPlaceId != id) {
      return;
    }
    final index = widget.catalog.cardPlaces.indexWhere(
      (place) => place.id == id,
    );
    if (index < 0 || _pages.page?.round() == index) return;
    final revision = ++_scrollRevision;
    _scrollTarget = id;
    try {
      if (AppMotion.reduce(context)) {
        _pages.jumpToPage(index);
      } else {
        await _pages.animateToPage(
          index,
          duration: AppMotion.standard,
          curve: AppMotion.enter,
        );
      }
    } finally {
      if (mounted && revision == _scrollRevision) _scrollTarget = null;
    }
  }

  @override
  void dispose() {
    _scrollRevision++;
    _pages.dispose();
    super.dispose();
  }

  double get _visibleHeight {
    final places = widget.catalog.cardPlaces;
    if (places.isEmpty) return 0;
    final page = _pageIndex.clamp(0, places.length - 1);
    double height = _cardHeights[places[page].id] ?? 208;
    // Reserve enough space for the pages peeking in on either side.
    for (final index in [page - 1, page + 1]) {
      if (index >= 0 && index < places.length) {
        height = math.max(height, _cardHeights[places[index].id] ?? 0);
      }
    }
    return height;
  }

  void _recordHeight(String id, double height) {
    if (!mounted || _cardHeights[id] == height) return;
    final currentHeight = _visibleHeight;
    _cardHeights[id] = height;
    if (_visibleHeight != currentHeight) setState(() {});
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final height = _visibleHeight;
      final scrollable = height > constraints.maxHeight;
      final pages = SizedBox(
        height: height,
        child: _buildPages(context, scrollable: scrollable),
      );
      if (!scrollable) return pages;
      // Keep the card at its natural size in a short keyboard viewport.
      // Vertical scrolling exposes the rest without affecting horizontal paging.
      return SizedBox(
        height: constraints.maxHeight,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: constraints.maxWidth < 360 ? 12 : 0,
          ),
          child: SingleChildScrollView(
            hitTestBehavior: HitTestBehavior.deferToChild,
            child: pages,
          ),
        ),
      );
    },
  );

  Widget _buildPages(BuildContext context, {required bool scrollable}) {
    final catalog = widget.catalog;
    final places = catalog.cardPlaces;
    return NotificationListener<ScrollNotification>(
      onNotification: (event) {
        if (event.depth != 0 || event.metrics.axis != Axis.horizontal) {
          return false;
        }
        if ((event is ScrollStartNotification && event.dragDetails != null) ||
            (event is ScrollUpdateNotification && event.dragDetails != null)) {
          _dragging = true;
          if (_scrollTarget != null) {
            _scrollRevision++;
            _scrollTarget = null;
          }
        }
        if (event is ScrollEndNotification &&
            _dragging &&
            _scrollTarget == null) {
          _dragging = false;
          final index = _pages.page?.round();
          if (index != null && index >= 0 && index < places.length) {
            _centeredId = places[index].id;
            catalog.select(places[index]);
          }
        }
        return false;
      },
      child: PageView.builder(
        controller: _pages,
        allowImplicitScrolling: true,
        hitTestBehavior: HitTestBehavior.deferToChild,
        findChildIndexCallback: (key) {
          if (key is! ValueKey<String>) return null;
          final index = places.indexWhere((place) => place.id == key.value);
          return index < 0 ? null : index;
        },
        itemCount: places.length + (catalog.hasMoreCards ? 1 : 0),
        onPageChanged: (index) {
          if (_pageIndex != index) setState(() => _pageIndex = index);
          if (index == places.length) {
            // Reaching the trailing page asks the catalog for places outside
            // the current map viewport too.
            if (catalog.hasMoreCards &&
                !catalog.loading &&
                catalog.error == null) {
              catalog.load(more: true);
            }
          } else if (index >= places.length - 4 &&
              catalog.hasMore &&
              !catalog.loading &&
              catalog.error == null) {
            catalog.load(more: true);
          }
        },
        itemBuilder: (context, index) {
          if (index == places.length) {
            return Center(
              child: catalog.loading
                  ? const CircularProgressIndicator()
                  : FilledButton.tonal(
                      onPressed: () => catalog.load(more: true),
                      child: Text(
                        catalog.error != null
                            ? context.l10n.catalogRetry
                            : context.l10n.catalogMore,
                      ),
                    ),
            );
          }
          final place = places[index];
          final language = context.l10n.locale.languageCode;
          final category = catalog.categories
              .where((c) => c.id == place.categoryId)
              .firstOrNull;
          final vibes = catalog.vibes
              .where((v) => place.vibeIds.contains(v.id))
              .map((v) => v.label(language))
              .join(' · ');
          return OverflowBox(
            key: ValueKey(place.id),
            alignment: scrollable
                ? Alignment.topCenter
                : Alignment.bottomCenter,
            minHeight: 0,
            maxHeight: double.infinity,
            child: _ReportCardHeight(
              onHeight: (height) => _recordHeight(place.id, height),
              child: LayoutBuilder(
                builder: (context, constraints) => Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
                  child: SizedBox(
                    width: math.max(0, constraints.maxWidth - 8),
                    child: DiscoverPlaceCard(
                      place: place,
                      category: category,
                      vibes: vibes,
                      distanceKm: catalog.distanceKm(place),
                      selected: catalog.selectedPlaceId == place.id,
                      onBranches: () async {
                        FocusScope.of(context).unfocus();
                        final branch = await pickPlaceBranch(
                          context,
                          place.toOutingPlace(),
                          latitude: catalog.userLocation?.latitude,
                          longitude: catalog.userLocation?.longitude,
                        );
                        if (context.mounted && branch != null) {
                          catalog.revealBranch(branch);
                        }
                      },
                      onSelect: () {
                        FocusScope.of(context).unfocus();
                        catalog.select(place);
                      },
                      onDetails: () => widget.onDetails(place),
                      onCreate: () => widget.onCreate(place),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A PageView imposes a height on its pages. Measure each card at its natural
/// text scale so the carousel can scroll vertically in a short viewport.
class _ReportCardHeight extends SingleChildRenderObjectWidget {
  const _ReportCardHeight({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _CardHeightBox(onHeight);

  @override
  void updateRenderObject(BuildContext context, _CardHeightBox renderObject) {
    renderObject.onHeight = onHeight;
  }
}

class _CardHeightBox extends RenderProxyBox {
  _CardHeightBox(this.onHeight);

  ValueChanged<double> onHeight;
  double? _height;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (_height == height) return;
    _height = height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached && _height == height) onHeight(height);
    });
  }
}
