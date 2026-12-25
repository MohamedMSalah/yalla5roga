import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/places/place_location.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/open_street_map_attribution.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';
import 'package:yalla_5roga/features/route_preview/presentation/providers/route_preview_provider.dart';
import 'package:yalla_5roga/features/route_preview/presentation/widgets/external_navigation_action.dart';
import 'package:yalla_5roga/features/route_preview/presentation/widgets/route_alternative_selector.dart';
import 'package:yalla_5roga/features/route_preview/presentation/widgets/route_information_card.dart';
import 'package:yalla_5roga/features/route_preview/presentation/widgets/route_preview_map.dart';
import 'package:yalla_5roga/features/route_preview/presentation/widgets/route_unavailable_state.dart';
import 'package:yalla_5roga/features/starting_location/presentation/widgets/starting_location_editor.dart';

class RoutePreviewContent extends StatefulWidget {
  const RoutePreviewContent({
    super.key,
    required this.target,
    this.fallbackDestination,
  });

  final RoutePreviewTarget target;
  final PlaceLocation? fallbackDestination;

  @override
  State<RoutePreviewContent> createState() => _RoutePreviewContentState();
}

class _RoutePreviewContentState extends State<RoutePreviewContent>
    with WidgetsBindingObserver {
  late final AppSyncProvider _sync;
  late final RoutePreviewProvider _provider;
  late SyncStatus _status;

  @override
  void initState() {
    super.initState();
    _provider = context.read<RoutePreviewProvider>();
    _sync = context.read<AppSyncProvider>()..addListener(_syncChanged);
    _status = _sync.status;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_provider.load());
    });
  }

  void _syncChanged() {
    final old = _status;
    _status = _sync.status;
    if (_status != old &&
        (_status == SyncStatus.offline ||
            (_status == SyncStatus.idle &&
                (old == SyncStatus.offline ||
                    old == SyncStatus.reconnecting)))) {
      unawaited(_provider.load());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_provider.load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sync.removeListener(_syncChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RoutePreviewProvider>();
    final l = context.l10n;
    final preview = provider.value;
    final error = provider.failure;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (provider.loading)
                LinearProgressIndicator(semanticsLabel: l.routePreviewTitle)
              else if (preview == null) ...[
                Text(
                  error == null
                      ? l.routePreviewUnavailable
                      : FailureMessageMapper.localize(error, l),
                ),
                if (widget.target.recommendation != null &&
                    error?.statusCode == 409)
                  Text(l.routePreviewRefreshMeetup)
                else
                  TextButton(onPressed: provider.load, child: Text(l.retry)),
              ],
              if (preview != null) ...[
                LayoutBuilder(
                  builder: (context, constraints) => SizedBox(
                    height: (constraints.maxWidth * .65).clamp(200.0, 340.0),
                    child: RoutePreviewMap(
                      preview: preview,
                      selected: provider.selected,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (preview.status != RoutePreviewStatus.available)
                  RouteUnavailableWidget(status: preview.status),
                RouteAlternativeSelector(
                  preview: preview,
                  selected: provider.selected,
                  onSelected: provider.select,
                ),
                RouteInformationCard(
                  preview: preview,
                  selected: provider.selected,
                ),
                if (preview.status == RoutePreviewStatus.available)
                  const Center(child: OpenStreetMapAttribution()),
                const SizedBox(height: 12),
                ExternalNavigationAction(destination: preview.destination),
              ] else if (widget.fallbackDestination?.hasCoordinates ==
                  true) ...[
                const SizedBox(height: 12),
                ExternalNavigationAction(
                  destination: (
                    point: LatLng(
                      widget.fallbackDestination!.latitude!,
                      widget.fallbackDestination!.longitude!,
                    ),
                    name: widget.fallbackDestination!.name,
                    arabicName: null,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              StartingLocationEditor(
                scope: widget.target.scope,
                inputVersion: preview?.inputVersion,
                actionOnly: preview != null,
                onChanged: provider.load,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
