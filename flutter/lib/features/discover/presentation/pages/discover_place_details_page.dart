import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_details_scaffold_body.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_directions_sheet.dart';

class DiscoverPlaceDetailsPage extends StatefulWidget {
  const DiscoverPlaceDetailsPage({
    super.key,
    required this.placeId,
    this.coverHeroTag,
    this.coverUrl,
    this.initialPlace,
    this.originLatitude,
    this.originLongitude,
    this.overviewExtra,
    this.selectDestination = false,
  });

  final String placeId;
  final SuggestedPlace? initialPlace;
  final double? originLatitude, originLongitude;
  final Widget? overviewExtra;
  final bool selectDestination;

  /// Hero tag of the card cover that opened this page. Only the gallery image
  /// that matches the tapped cover takes part in the flight.
  final String? coverHeroTag;

  /// Cover URL from the card (may differ from a live-API gallery[0]).
  final String? coverUrl;

  /// Builds a gallery that always contains the card cover when the URL is
  /// known. Live APIs often send a different first gallery photo than
  /// `coverImageUrl`.
  @visibleForTesting
  static ({List<DiscoverPlaceImage> gallery, int coverIndex}) heroGallery({
    required SuggestedPlace place,
    String? tappedCoverUrl,
  }) {
    final cover = (tappedCoverUrl ?? place.coverImageUrl).trim();
    final images = place.images.isNotEmpty
        ? List<DiscoverPlaceImage>.from(place.images)
        : [DiscoverPlaceImage(imageUrl: place.coverImageUrl)];
    if (cover.isEmpty) {
      return (gallery: images, coverIndex: -1);
    }
    final existing = images.indexWhere((image) => image.imageUrl == cover);
    if (existing >= 0) {
      return (gallery: images, coverIndex: existing);
    }
    return (
      gallery: [
        DiscoverPlaceImage(imageUrl: cover),
        ...images,
      ],
      coverIndex: 0,
    );
  }

  @override
  State<DiscoverPlaceDetailsPage> createState() => _DiscoverPlaceDetailsState();
}

class _DiscoverPlaceDetailsState extends State<DiscoverPlaceDetailsPage>
    with SingleTickerProviderStateMixin {
  SuggestedPlace? _place;
  int _photoIndex = 0;
  int _loadRevision = 0;
  bool _loading = true, _failed = false;
  bool _unavailable = false;
  StreamSubscription<void>? _changes;
  late final PageController _photos = PageController();
  late final TabController _tabs;
  late final PlaceCatalogProvider _taxonomy;
  int _activeTab = 0;
  bool _reviewsStarted = false;

  Future<void> _chooseDirections(SuggestedPlace place) async {
    final latitude = place.latitude;
    final longitude = place.longitude;
    if (latitude == null || longitude == null) return;
    final apps = await AppLauncher.availableNavigationApps(
      latitude: latitude,
      longitude: longitude,
    );
    if (!mounted) return;
    final selected = await showModalBottomSheet<NavigationApp>(
      context: context,
      showDragHandle: true,
      builder: (context) => PlaceDirectionsSheet(apps: apps),
    );
    if (selected == null) return;
    final opened = await AppLauncher.openDirectionsIn(
      app: selected,
      latitude: latitude,
      longitude: longitude,
    );
    if (!opened && mounted) {
      AppSnackBar.showError(context.l10n.couldNotOpenLink);
    }
  }

  void _openInDiscover(SuggestedPlace place, {bool allBranches = false}) {
    context.read<ShellProvider>().revealPlace(
      place,
      brandId: allBranches ? place.brandId : null,
    );
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _onTabChange() {
    if (_activeTab != _tabs.index && mounted) {
      setState(() {
        _activeTab = _tabs.index;
        if (_activeTab == 2) _reviewsStarted = true;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    final provider = context.read<DiscoverProvider>();
    _taxonomy = PlaceCatalogProvider(provider.repository)..loadDefinitions();
    _place = widget.initialPlace ?? provider.findById(widget.placeId);
    _tabs = TabController(length: 3, vsync: this);
    _tabs.addListener(_onTabChange);
    _changes = provider.repository.catalogChanges.listen(
      (_) => _load(forceRefresh: false),
    );
    unawaited(_load());
  }

  Future<void> _load({bool forceRefresh = true}) async {
    final revision = ++_loadRevision;
    final result = await context.read<DiscoverProvider>().repository.getPlace(
      widget.placeId,
      forceRefresh: forceRefresh,
    );
    if (!mounted || revision != _loadRevision) return;
    setState(() {
      _loading = false;
      result.fold(
        (failure) {
          _failed = true;
          _unavailable = failure.statusCode == 404 || failure.statusCode == 410;
          if (_unavailable) _place = null;
        },
        (place) {
          _failed = false;
          _unavailable = false;
          _place = place;
        },
      );
    });
  }

  @override
  void dispose() {
    _changes?.cancel();
    _tabs.dispose();
    _photos.dispose();
    _taxonomy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final place = _place;
    final laidOut = place == null
        ? (gallery: const <DiscoverPlaceImage>[], coverIndex: 0)
        : DiscoverPlaceDetailsPage.heroGallery(
            place: place,
            tappedCoverUrl: widget.coverUrl,
          );
    return PlaceDetailsScaffoldBody(
      place: place,
      loading: _loading,
      unavailable: _unavailable,
      failed: _failed,
      gallery: laidOut.gallery,
      coverIndex: laidOut.coverIndex,
      photoIndex: _photoIndex,
      photos: _photos,
      tabs: _tabs,
      taxonomy: _taxonomy,
      reviewsStarted: _reviewsStarted,
      selectDestination: widget.selectDestination,
      coverHeroTag: widget.coverHeroTag,
      overviewExtra: widget.overviewExtra,
      originLatitude: widget.originLatitude,
      originLongitude: widget.originLongitude,
      onRetry: _load,
      onPhotoChanged: (index) => setState(() => _photoIndex = index),
      onOpenBranchMap: place == null || place.brandId.isEmpty
          ? null
          : () => _openInDiscover(place, allBranches: true),
      onBranchSelected: (branch) => Get.to(
        () => DiscoverPlaceDetailsPage(
          placeId: branch.id,
          initialPlace: branch,
          originLatitude: widget.originLatitude,
          originLongitude: widget.originLongitude,
        ),
      ),
      onDirections: () {
        if (place != null) _chooseDirections(place);
      },
      onPlan: () {
        if (place == null) return;
        if (widget.selectDestination) {
          Navigator.of(context).pop(place);
        } else {
          Get.to(() => CreateOutingPage(suggestedPlace: place));
        }
      },
    );
  }
}
