import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/map_controls.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_catalog_results_status.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_header.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_location_message.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_controls.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_overlay_layout.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_place_carousel.dart';

class DiscoverMapOverlays extends StatelessWidget {
  const DiscoverMapOverlays({
    super.key,
    required this.map,
    required this.locationsToggle,
    required this.catalog,
    required this.basemap,
    required this.onInsets,
    required this.onBasemapChanged,
    required this.onCreate,
    required this.onDetails,
  });

  final Widget map;
  final Widget? locationsToggle;
  final DiscoverMapProvider catalog;
  final DiscoverBasemap basemap;
  final void Function(double, double) onInsets;
  final ValueChanged<DiscoverBasemap> onBasemapChanged;
  final ValueChanged<SuggestedPlace> onCreate;
  final ValueChanged<SuggestedPlace> onDetails;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final offline = context.select(
      (AppSyncProvider? provider) => provider?.status == SyncStatus.offline,
    );
    final status = catalog.resultsStatus(offline: offline);
    final safeBottom = keyboard ? 0.0 : MediaQuery.paddingOf(context).bottom;
    return Stack(
      fit: StackFit.expand,
      children: [
        map,
        SafeArea(
          bottom: !keyboard,
          child: CustomMultiChildLayout(
            delegate: DiscoverOverlayLayout(
              direction: Directionality.of(context),
              safeBottom: safeBottom,
              onInsets: onInsets,
            ),
            children: [
              LayoutId(
                id: DiscoverOverlay.header,
                child: DiscoverHeader(catalog: catalog),
              ),
              if (!keyboard)
                LayoutId(
                  id: DiscoverOverlay.controls,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: DiscoverOverlayLayout.mapControlMargin,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      spacing: AppSpacing.sm,
                      children: [
                        if (locationsToggle != null)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(
                                end: DiscoverMapControls.extent + AppSpacing.sm,
                              ),
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                heightFactor: 1,
                                child: locationsToggle,
                              ),
                            ),
                          ),
                        MapCurrentLocationButton(
                          onPressed: () => catalog.locate(),
                          busy: catalog.locating,
                        ),
                      ],
                    ),
                  ),
                ),
              if (!keyboard)
                LayoutId(
                  id: DiscoverOverlay.mapToolbar,
                  child: DiscoverMapControls(
                    basemap: basemap,
                    onBasemapChanged: onBasemapChanged,
                    onResetNorth: catalog.mapController.resetOrientation,
                  ),
                ),
              if (status != null)
                LayoutId(
                  id: DiscoverOverlay.status,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Material(
                      color: context.palette.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          Responsive.radiusMd,
                        ),
                        side: BorderSide(color: context.palette.border),
                      ),
                      child: DiscoverCatalogResultsStatus(
                        status: status,
                        catalog: catalog,
                      ),
                    ),
                  ),
                ),
              if (catalog.cardCount > 0)
                LayoutId(
                  id: DiscoverOverlay.cards,
                  child: DiscoverPlaceCarousel(
                    catalog: catalog,
                    onCreate: onCreate,
                    onDetails: onDetails,
                  ),
                ),
              if (!keyboard && catalog.locationIssue != null)
                LayoutId(
                  id: DiscoverOverlay.locationMessage,
                  child: DiscoverLocationMessage(issue: catalog.locationIssue),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
