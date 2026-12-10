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
  late final PageController _pages;
  final _cardHeights = <String, double>{};
  int _pageIndex = 0;
  int _generation = 0;
  int _selectionRequest = 0;
  int? _selectionWaitingForPage;
  String? _scrollTarget;
  bool _dragging = false;
  int _scrollRevision = 0;

  @override
  void initState() {
    super.initState();
    final catalog = widget.catalog;
    _generation = catalog.cardGeneration;
    _selectionRequest = catalog.selectionRequest;
    _pageIndex = math.max(0, catalog.cardIndexOf(catalog.selectedPlaceId));
    _pages = PageController(viewportFraction: .92, initialPage: _pageIndex);
    catalog.cardChanges.addListener(_cardsChanged);
    _requestPage(_pageIndex);
  }

  @override
  void didUpdateWidget(covariant DiscoverPlaceCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final catalog = widget.catalog;
    if (oldWidget.catalog != catalog) {
      oldWidget.catalog.cardChanges.removeListener(_cardsChanged);
      catalog.cardChanges.addListener(_cardsChanged);
    }
    final reset = _generation != catalog.cardGeneration;
    if (reset) {
      _generation = catalog.cardGeneration;
      _scrollRevision++;
      _scrollTarget = null;
      _selectionWaitingForPage = null;
      _dragging = false;
      _cardHeights.clear();
      final index = catalog.cardStartIndex;
      _pageIndex = index;
      final generation = _generation;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || generation != _generation || !_pages.hasClients) return;
        _pages.jumpToPage(index);
        _requestPage(index);
      });
    }
    if (_selectionRequest != catalog.selectionRequest || reset) {
      _selectionRequest = catalog.selectionRequest;
      if (catalog.selectedPlaceId case final id?) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _focus(id));
      }
    }
  }

  void _cardsChanged() {
    if (!mounted) return;
    setState(() {});
    if (_selectionWaitingForPage case final index?) {
      if (widget.catalog.cardAt(index) != null) {
        _selectionWaitingForPage = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageIndex == index && !_dragging) {
            widget.catalog.selectFromScroll(index);
          }
        });
      }
    }
  }

  void _requestPage(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && index == _pageIndex) widget.catalog.ensureCards(index);
    });
  }

  Future<void> _focus(String id) async {
    if (!mounted ||
        !_pages.hasClients ||
        _scrollTarget == id ||
        widget.catalog.selectedPlaceId != id) {
      return;
    }
    final index = widget.catalog.cardIndexOf(id);
    if (index < 0 || _pages.page?.round() == index) return;
    final revision = ++_scrollRevision;
    _scrollTarget = id;
    try {
      if (AppMotion.reduce(context) || (index - _pageIndex).abs() > 2) {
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
    widget.catalog.cardChanges.removeListener(_cardsChanged);
    _pages.dispose();
    super.dispose();
  }

  double get _visibleHeight {
    final catalog = widget.catalog;
    if (catalog.cardCount == 0) return 0;
    final page = _pageIndex.clamp(0, catalog.cardCount - 1);
    var height = _cardHeights[catalog.cardAt(page)?.id] ?? 208.0;
    for (final index in [page - 1, page + 1]) {
      height = math.max(height, _cardHeights[catalog.cardAt(index)?.id] ?? 0);
    }
    return height;
  }

  void _recordHeight(String id, double height) {
    if (!mounted || _cardHeights[id] == height) return;
    final currentHeight = _visibleHeight;
    _cardHeights.remove(id);
    _cardHeights[id] = height;
    if (_cardHeights.length > 16) _cardHeights.remove(_cardHeights.keys.first);
    if (_visibleHeight != currentHeight) setState(() {});
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final height = _visibleHeight;
      final scrollable = height > constraints.maxHeight;
      // Keep the card at its natural size in a short keyboard viewport.
      // Vertical scrolling exposes the rest without affecting horizontal paging.
      return SizedBox(
        height: math.min(height, constraints.maxHeight),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: scrollable && constraints.maxWidth < 360 ? 12 : 0,
          ),
          child: SingleChildScrollView(
            physics: scrollable
                ? const ClampingScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            hitTestBehavior: HitTestBehavior.deferToChild,
            child: SizedBox(
              height: height,
              child: _buildPages(context, scrollable: scrollable),
            ),
          ),
        ),
      );
    },
  );

  Widget _buildPages(BuildContext context, {required bool scrollable}) {
    final catalog = widget.catalog;
    final count = catalog.cardCount;
    return NotificationListener<ScrollNotification>(
      onNotification: (event) {
        if (event.depth != 0 || event.metrics.axis != Axis.horizontal) {
          return false;
        }
        if ((event is ScrollStartNotification && event.dragDetails != null) ||
            (event is ScrollUpdateNotification && event.dragDetails != null) ||
            (event is UserScrollNotification &&
                event.direction != ScrollDirection.idle &&
                _scrollTarget == null)) {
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
          if (index != null) {
            if (catalog.cardAt(index) == null) {
              _selectionWaitingForPage = index;
            } else {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _pageIndex == index && !_dragging) {
                  catalog.selectFromScroll(index);
                }
              });
            }
          }
        }
        return false;
      },
      child: PageView.builder(
        controller: _pages,
        physics: const ClampingScrollPhysics(),
        allowImplicitScrolling: true,
        hitTestBehavior: HitTestBehavior.deferToChild,
        findChildIndexCallback: (key) {
          if (key is! ValueKey<String>) return null;
          final index = catalog.cardIndexOf(key.value);
          return index < 0 ? null : index;
        },
        itemCount: count + (catalog.hasMoreCards ? 1 : 0),
        onPageChanged: (index) {
          if (_pageIndex != index) setState(() => _pageIndex = index);
          _requestPage(index);
        },
        itemBuilder: (context, index) {
          final place = catalog.cardAt(index);
          if (place == null) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(22),
                child: catalog.cardPageFailed
                    ? Center(
                        child: FilledButton.tonal(
                          onPressed: () =>
                              catalog.ensureCards(index, retry: true),
                          child: Text(context.l10n.catalogRetry),
                        ),
                      )
                    : null,
              ),
            );
          }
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
                      outsideViewport: catalog.isOutsideViewport(place),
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
