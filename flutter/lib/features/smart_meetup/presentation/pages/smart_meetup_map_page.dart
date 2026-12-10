import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/maps/yalla_map_markers.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_place_details_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_repository.dart';
import 'package:yalla_5roga/features/starting_location/domain/repositories/starting_location_repository.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_result_handoff_model.dart';
import '../../domain/entities/meetup_results.dart';
import '../../domain/entities/meetup_session.dart';
import '../../domain/repositories/meetup_discovery_repository.dart';
import '../../domain/repositories/smart_meetup_repository.dart';
import '../../domain/smart_meetup_realtime.dart';
import '../providers/meetup_map_route_provider.dart';
import '../providers/meetup_map_state.dart';
import '../providers/meetup_preferences_provider.dart';
import '../providers/meetup_reachability_overlay.dart';
import '../providers/meetup_search_provider.dart';
import '../widgets/applied_preferences_bar.dart';
import '../widgets/meetup_preferences_bottom_sheet.dart';
import '../widgets/meetup_venue_selection_sheet.dart';
import '../widgets/smart_meetup_map_canvas.dart';
import '../widgets/smart_meetup_map_header.dart';
import '../widgets/smart_meetup_map_dock.dart';
import '../widgets/smart_meetup_realtime_route.dart';
import '../widgets/stale_meetup_result_dialog.dart';

class SmartMeetupMapPage extends StatefulWidget {
  const SmartMeetupMapPage({
    super.key,
    required this.session,
    required this.options,
    this.groupId,
    this.selectionLimit,
  });

  final MeetupSession session;
  final MeetupFilterOptions? options;
  final String? groupId;
  final int? selectionLimit;

  @override
  State<SmartMeetupMapPage> createState() => _SmartMeetupMapPageState();
}

class _SmartMeetupMapPageState extends State<SmartMeetupMapPage>
    with WidgetsBindingObserver, SmartMeetupRealtimeRoute<SmartMeetupMapPage> {
  late final AuthProvider _auth;
  late final AppSyncProvider _sync;
  late final StartingLocationRepository _locations;
  late final String? _account;
  late final MeetupSearchProvider _search;
  late final MeetupPreferencesProvider _options;
  late final MeetupMapRouteProvider _route;
  final _map = MeetupMapInteraction();
  final _selection = MeetupMapSelection();
  final _pins = MeetupPinEntrance();
  final _exploration = MeetupReachabilityOverlay();
  MeetupSession? _originSession;
  bool _opening = false;
  bool _listView = false;
  double _minimumSheetSize = .24;
  final _sheet = DraggableScrollableController();

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>()..addListener(_accountChanged);
    _account = _auth.user?.id;
    _sync = context.read<AppSyncProvider>()..addListener(_syncChanged);
    _locations = context.read<StartingLocationRepository>();
    final sessions = context.read<SmartMeetupRepository>();
    _options = MeetupPreferencesProvider(sessions, _account)
      ..options = widget.options;
    _route = MeetupMapRouteProvider(
      context.read<RoutePreviewRepository>(),
      _account,
      widget.session.id,
    );
    _search = MeetupSearchProvider(
      repository: context.read<MeetupDiscoveryRepository>(),
      sessions: sessions,
      realtime: context.read<SmartMeetupRealtime>(),
      account: _account,
      initial: widget.session,
    )..setOffline(_sync.status == SyncStatus.offline);
    _search.addListener(_sessionChanged);
    _search.recommendations.addListener(_resultsChanged);
    _selection.addListener(_route.clear);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _options.options == null) {
        unawaited(_options.loadOptions());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = AppMotion.reduce(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pins.setReducedMotion(reduce);
      _exploration.setReducedMotion(reduce, _search);
    });
  }

  @override
  void setMeetupRouteActive(bool active) {
    _search.setActive(active);
    _exploration.synchronize(_search);
  }

  void _syncChanged() => _search.setOffline(_sync.status == SyncStatus.offline);
  void _accountChanged() {
    if (_auth.user?.id == _account) return;
    _options.close();
    _search.accountChanged(_auth.user?.id);
  }

  void _sessionChanged() {
    // Invalidation or a disconnected session clears sensitive origin markers
    // and route previews until the server verifies the input version again.
    final session = _search.inputsVerified ? _search.session : null;
    if (session?.inputVersion != _originSession?.inputVersion) {
      _originSession = session;
      _route.clear();
      unawaited(_map.updateOrigins(session, _account, _locations));
    }
    _exploration.synchronize(_search);
  }

  void _resultsChanged() {
    final rows = _search.recommendations.value;
    _selection.reconcile(rows);
    _pins.update(rows);
    // The search publishes the verified session before this next frame.
    // Include its available origins in the one automatic camera update.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(rows, _search.recommendations.value)) return;
      _map.frameFirstResults(
        rows
            .map((row) => row.place.toOutingPlace())
            .where(YallaMapMarkers.validPoint)
            .toList(),
      );
    });
  }

  bool get _isCurrent =>
      mounted &&
      _account == _auth.user?.id &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _filters() async {
    final session = _search.session;
    if (session == null) return;
    final current = _search.staleSearch ? null : _search.search;
    final preferences = current?.preferences ?? session.preferences;
    final areaIds = current?.areaIds ?? const <String>{};
    if (!_search.inputsVerified ||
        _search.offline ||
        _search.running ||
        _search.busy) {
      await AppBottomSheet.show<void>(
        context: context,
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Text(
              context.l10n.meetupPreferences,
              style: context.texts.titleLarge,
            ),
            AppliedPreferencesBar(
              preferences: preferences,
              options: _options.options,
              areaIds: areaIds,
            ),
          ],
        ),
      );
      return;
    }
    unawaited(_options.loadOptions());
    final draft = await AppBottomSheet.show<MeetupFilterDraft>(
      context: context,
      builder: (_) => MeetupPreferencesBottomSheet(
        initial: preferences,
        initialAreaIds: areaIds,
        canEditPreferences: session.canManage,
        options: _options,
      ),
    );
    if (draft != null &&
        _isCurrent &&
        session.inputVersion == _search.session?.inputVersion) {
      _search.changeFilters(
        session.canManage ? draft.preferences : null,
        draft.areaIds,
      );
    }
  }

  void _view(bool list) {
    setState(() => _listView = list);
    if (_sheet.isAttached) {
      final target = list ? 1.0 : .44.clamp(_minimumSheetSize, 1.0);
      if (AppMotion.reduce(context)) {
        _sheet.jumpTo(target);
      } else {
        unawaited(
          _sheet.animateTo(
            target,
            duration: AppMotion.of(context, AppMotion.standard),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    }
  }

  Future<void> _showRoute() async {
    final picked = _selection.value;
    final version = _search.search?.inputVersion;
    if (picked == null || version == null || !_search.canUsePlaces) return;
    if (_route.overlay != null) {
      _route.clear();
      return;
    }
    final overlay = await _route.show(picked, version);
    if (!_isCurrent ||
        overlay == null ||
        picked != _selection.value ||
        version != _search.search?.inputVersion) {
      return;
    }
    _map.frame(overlay.selected);
  }

  Future<void> _use(
    String calculationId,
    Set<String> ids, {
    bool details = false,
  }) async {
    if (_opening || !_isCurrent) return;
    _opening = true;
    try {
      final checked = await _search.validate(calculationId, ids);
      if (!mounted || !_isCurrent) return;
      if (checked == null) {
        final failure = _search.validationFailure;
        final code = failure?.statusCode;
        if (_search.authorized &&
            (failure == null || code == 404 || code == 409)) {
          final restart = await StaleMeetupResultDialog.show(context);
          if (restart && _isCurrent) _search.restart();
        } else if (failure != null && _search.authorized) {
          context.showSnack(
            FailureMessageMapper.localize(failure, context.l10n),
          );
        }
        return;
      }
      if (details) {
        await Get.to(() => DiscoverPlaceDetailsPage(placeId: ids.single));
        return;
      }
      final groupId = widget.groupId;
      final group = groupId == null
          ? null
          : context.read<GroupsProvider>().findById(groupId);
      if (groupId != null && group == null) return;
      final handoff = MeetupResultHandoffModel(
        sessionId: widget.session.id,
        calculationId: calculationId,
        groupId: groupId,
        places: checked.recommendations
            .where((row) => ids.contains(row.place.id))
            .map((row) => row.place.toOutingPlace()),
      );
      if (widget.selectionLimit != null) {
        Navigator.of(context).pop(handoff);
      } else {
        await Get.to(
          () => CreateOutingPage(
            group: group,
            meetupSelection: handoff,
            suggestionOwner: _account,
          ),
        );
      }
    } finally {
      _opening = false;
    }
  }

  Future<void> _selectForVoting() async {
    final byCalculation = <String, List<MeetupRecommendation>>{};
    for (final row in _search.recommendations.value) {
      if (row.discoveryBatchId case final calculation?) {
        (byCalculation[calculation] ??= []).add(row);
      }
    }
    final selectedBatch = byCalculation[_selection.value?.calculationId];
    final batch = (selectedBatch?.length ?? 0) >= 2
        ? selectedBatch
        : byCalculation.values.where((rows) => rows.length >= 2).lastOrNull;
    if (batch == null || !_search.canUsePlaces) return;
    final calculation = batch.first.discoveryBatchId!;
    final ids = await MeetupVenueSelectionSheet.show(
      context,
      state: _search,
      isAvailable: () =>
          _search.canUsePlaces &&
          _search.recommendations.value.any(
            (row) => row.discoveryBatchId == calculation,
          ),
      isOffline: () => _search.offline,
      recommendations: batch,
      limit: widget.selectionLimit ?? 5,
    );
    if (ids != null && _isCurrent) await _use(calculation, ids);
  }

  @override
  void dispose() {
    _sync.removeListener(_syncChanged);
    _auth.removeListener(_accountChanged);
    _search.dispose();
    _options.dispose();
    _route.dispose();
    _pins.dispose();
    _exploration.dispose();
    _selection.dispose();
    _map.dispose();
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: _search),
      ChangeNotifierProvider.value(value: _options),
      ChangeNotifierProvider.value(value: _map),
      ChangeNotifierProvider.value(value: _selection),
      ChangeNotifierProvider.value(value: _pins),
      Provider.value(value: _exploration),
      ChangeNotifierProvider.value(value: _route),
    ],
    child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SmartMeetupMapHeader(
              groupId: widget.groupId,
              onFilters: _filters,
              onList: () => _view(true),
              onMap: () => _view(false),
              listView: _listView,
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _minimumSheetSize =
                      ((120 + MediaQuery.textScalerOf(context).scale(28)) /
                              constraints.maxHeight)
                          .clamp(.24, 1.0);
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: Offstage(
                          offstage: _listView,
                          child: const SmartMeetupMapCanvas(),
                        ),
                      ),
                      DraggableScrollableSheet(
                        controller: _sheet,
                        initialChildSize: .44.clamp(_minimumSheetSize, 1.0),
                        minChildSize: _minimumSheetSize,
                        maxChildSize: 1,
                        builder: (context, scrollController) =>
                            SmartMeetupMapDock(
                              scrollController: scrollController,
                              account: _account,
                              onRoute: _showRoute,
                              onUse: (calculation, ids) =>
                                  _use(calculation, ids),
                              onDetails: (pick) => _use(pick.calculationId, {
                                pick.placeId,
                              }, details: true),
                              onVoting: _selectForVoting,
                              selectionLimit: widget.selectionLimit ?? 5,
                            ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
