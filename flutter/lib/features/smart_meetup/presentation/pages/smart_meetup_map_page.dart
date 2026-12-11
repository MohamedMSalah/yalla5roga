import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/maps/yalla_map_markers.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_place_details_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';
import 'package:yalla_5roga/features/starting_location/domain/repositories/starting_location_repository.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_reachability.dart';
import '../../domain/entities/meetup_result_handoff_model.dart';
import '../../domain/entities/meetup_results.dart';
import '../../domain/entities/meetup_session.dart';
import '../../domain/repositories/meetup_discovery_repository.dart';
import '../../domain/repositories/smart_meetup_repository.dart';
import '../../domain/smart_meetup_realtime.dart';
import '../providers/meetup_map_state.dart';
import '../providers/meetup_preferences_provider.dart';
import '../providers/meetup_reachability_overlay.dart';
import '../providers/meetup_search_provider.dart';
import '../providers/smart_meetup_provider.dart';
import '../widgets/group_meetup_map_overlays.dart';
import '../widgets/group_meetup_map_participants_sheet.dart';
import '../widgets/group_meetup_preferences.dart';
import '../widgets/meetup_preferences_bottom_sheet.dart';
import '../widgets/meetup_venue_selection_sheet.dart';
import '../widgets/meetup_transportation_section.dart';
import '../widgets/smart_meetup_map_canvas.dart';
import '../widgets/smart_meetup_realtime_route.dart';
import '../widgets/stale_meetup_result_dialog.dart';

import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/applied_meetup_preferences_sheet.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/standalone_meetup_results_layout.dart';

class SmartMeetupMapPage extends StatefulWidget {
  const SmartMeetupMapPage({
    super.key,
    this.session,
    required this.options,
    this.groupId,
    this.selectionLimit,
    this.searchPreferences,
  }) : assert(session != null || groupId != null);

  final MeetupSession? session;
  final MeetupPreferences? searchPreferences;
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
  late final MeetupPreferencesProvider _options;
  GroupsProvider? _groups;
  MeetupSearchProvider? _sessionSearch;
  MeetupSearchProvider get _search => _sessionSearch!;
  SmartMeetupProvider? _sessionLoader;
  bool _loadingSession = false;
  bool _sessionFailure = false;
  bool _active = false;
  bool _showingPlaceDetails = false;
  bool _showingGroupSheet = false;
  bool get _compact => widget.groupId != null;
  late MeetupPreferences _draft =
      widget.searchPreferences ?? const MeetupPreferences();
  bool _editing = false;
  late final _map = MeetupMapInteraction(groupMap: _compact);
  final _selection = MeetupMapSelection();
  late final _pins = MeetupPinEntrance(
    highlightBest: _compact,
    stagger: _compact,
  );
  late final _exploration = MeetupReachabilityOverlay(animateSearch: _compact);
  MeetupSession? _originSession;
  List<MeetupRecommendation> _visibleRows = const [];
  ReachableGeometry? _visibleGeometry;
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
    if (widget.groupId case final groupId?) {
      _groups = context.read<GroupsProvider>()..openGroup(groupId);
      _map.addListener(_synchronizeExploration);
    }
    if (widget.session case final initial?) _attachSearch(initial);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.groupId case final groupId?) {
        unawaited(_groups!.ensureGroupLoaded(groupId));
      }
      if (_options.options == null) unawaited(_options.loadOptions());
    });
  }

  void _attachSearch(MeetupSession session) {
    _sessionSearch = MeetupSearchProvider(
      repository: context.read<MeetupDiscoveryRepository>(),
      sessions: context.read<SmartMeetupRepository>(),
      realtime: context.read<SmartMeetupRealtime>(),
      account: _account,
      initial: session,
      searchPreferences: widget.searchPreferences,
      manualStart: _compact,
      recoverResultsOnOpen: widget.session != null,
    )..setOffline(_sync.status == SyncStatus.offline);
    _search.addListener(_sessionChanged);
    _search.recommendations.addListener(_resultsChanged);
    _search.setActive(_active);
  }

  void _prepareAgain() {
    if (!_isCurrent || _sync.status == SyncStatus.offline) return;
    if (_sessionSearch case final previous?) {
      previous.removeListener(_sessionChanged);
      previous.recommendations.removeListener(_resultsChanged);
      previous.dispose();
      _sessionSearch = null;
      _originSession = null;
      _visibleRows = const [];
      _visibleGeometry = null;
      _selection.value = null;
      _pins.update(const []);
      _exploration.clear();
      _map.resetSession();
    }
    unawaited(_prepareSearch());
  }

  Future<void> _prepareSearch() async {
    if (_loadingSession ||
        _sessionSearch != null ||
        _account == null ||
        _auth.user?.id != _account ||
        _sync.status == SyncStatus.offline) {
      return;
    }
    setState(() {
      _loadingSession = true;
      _sessionFailure = false;
    });
    final loader = _sessionLoader = SmartMeetupProvider(
      context.read<SmartMeetupRepository>(),
      widget.groupId,
      _account,
      loadOptionsWithSession: false,
    );
    try {
      await loader.open();
      if (!mounted || _auth.user?.id != _account) return;
      final session = loader.session;
      if (session == null || session.status != MeetupSessionStatus.active) {
        setState(() => _sessionFailure = true);
      } else {
        setState(() => _attachSearch(session));
      }
    } finally {
      if (identical(_sessionLoader, loader)) {
        _sessionLoader = null;
        loader.dispose();
      }
      if (mounted) setState(() => _loadingSession = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = AppMotion.reduce(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pins.setReducedMotion(reduce);
      _exploration.setReducedMotion(reduce);
    });
  }

  @override
  void setMeetupRouteActive(bool active) {
    if ((_active != active, widget.groupId) case (true, final String groupId)) {
      if (active) {
        _sync.retainRealtime(this, groupId: groupId, revalidate: false);
      } else {
        _sync.releaseRealtime(this);
      }
    }
    _active = active;
    if (_sessionSearch case final search?) {
      search.setActive(active || _showingPlaceDetails || _showingGroupSheet);
      if (_compact) {
        _sessionChanged();
      } else {
        _synchronizeExploration();
      }
    } else if (active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_sessionFailure) unawaited(_prepareSearch());
      });
    }
  }

  void _syncChanged() {
    final offline = _sync.status == SyncStatus.offline;
    if (_sessionSearch case final search?) {
      search.setOffline(offline);
    } else if (mounted) {
      setState(() {});
      if (!offline && _active && !_sessionFailure) unawaited(_prepareSearch());
    }
  }

  void _accountChanged() {
    if (_auth.user?.id == _account) return;
    _options.close();
    _sessionLoader?.accountChanged(_auth.user?.id);
    _sessionSearch?.accountChanged(_auth.user?.id);
    if (mounted && _sessionSearch == null) {
      setState(() => _sessionFailure = true);
    }
  }

  void _sessionChanged() {
    // Clear sensitive origin markers until the server confirms current inputs.
    final session = _search.inputsVerified ? _search.session : null;
    if (session?.id != _originSession?.id ||
        session?.inputVersion != _originSession?.inputVersion) {
      _originSession = session;
      unawaited(
        _map.updateOrigins(session, _account, _locations, compact: _compact),
      );
    }
    if (_compact) {
      _resultsChanged();
    } else {
      _synchronizeExploration();
    }
  }

  void _synchronizeExploration() {
    if (_sessionSearch case final search?) {
      _exploration.synchronize(
        search,
        origins: _map.origins,
        colors: _map.originColors,
      );
    }
  }

  void _resultsChanged() {
    _synchronizeExploration();
    final rows = !_compact || _search.canUsePlaces
        ? _search.recommendations.value
        : const <MeetupRecommendation>[];
    final geometry = _compact && _search.canUsePlaces
        ? _search.currentResults?.sharedGeometry
        : null;
    if (_compact &&
        identical(rows, _visibleRows) &&
        identical(geometry, _visibleGeometry)) {
      return;
    }
    _visibleRows = rows;
    _visibleGeometry = geometry;
    _selection.reconcile(rows);
    _pins.update(rows, initialDelay: _exploration.pinDelay);
    // The search publishes the verified session before this next frame.
    // Include its available origins in the one automatic camera update.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !identical(rows, _visibleRows) ||
          !identical(geometry, _visibleGeometry) ||
          _sessionSearch == null) {
        return;
      }
      _map.frameFirstResults(
        rows
            .map((row) => row.place.toOutingPlace())
            .where(YallaMapMarkers.validPoint)
            .toList(),
        sharedGeometry: geometry,
      );
    });
  }

  bool get _isCurrent =>
      mounted &&
      _account != null &&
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
        builder: (context) => AppliedMeetupPreferencesSheet(
          preferences: preferences,
          options: _options.options,
          areaIds: areaIds,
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

  Future<void> _editGroupFilter(GroupMeetupFilter filter) async {
    if (!_isCurrent ||
        _showingGroupSheet ||
        _sessionSearch?.running == true ||
        _sessionSearch?.busy == true) {
      return;
    }
    _showingGroupSheet = true;
    final MeetupPreferences? draft;
    try {
      draft = await GroupMeetupPreferencesSheet.edit(
        context,
        _draft,
        _options,
        filter: filter,
      );
    } finally {
      _showingGroupSheet = false;
      if (mounted) _sessionSearch?.setActive(_active);
    }
    if (draft case final updated? when _isCurrent) {
      setState(() {
        _draft = updated;
        _editing = true;
      });
    }
  }

  void _showGroupFilters() {
    setState(() {
      _draft = _sessionSearch?.search?.preferences ?? _draft;
      _editing = true;
      _selection.value = null;
    });
  }

  void _startGroupSearch() {
    final search = _sessionSearch;
    if (!_isCurrent || search == null || !search.canStart) return;
    setState(() => _editing = false);
    _selection.value = null;
    search.start(_draft);
  }

  Future<void> _participants() async {
    if (!_isCurrent || _showingGroupSheet) return;
    _showingGroupSheet = true;
    final bool? locations;
    try {
      locations = await AppBottomSheet.show<bool>(
        context: context,
        builder: (_) => GroupMeetupMapParticipantsSheet(
          search: _sessionSearch,
          account: _account,
          groupId: widget.groupId!,
        ),
      );
    } finally {
      _showingGroupSheet = false;
      if (mounted) _sessionSearch?.setActive(_active);
    }
    if (locations == true && _isCurrent) _openLocations();
  }

  void _openLocations() => Get.to(() => const MyLocationsPage());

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

  Future<void> _use(
    String calculationId,
    Set<String> ids, {
    bool details = false,
  }) async {
    if (_opening || !_isCurrent) return;
    _opening = true;
    try {
      if (details) {
        await _showDetails(calculationId, ids.single);
        return;
      }
      final checked = await _search.validate(calculationId, ids);
      if (!mounted || !_isCurrent) return;
      if (checked == null) {
        final failure = _search.validationFailure;
        final code = failure?.statusCode;
        if (_search.authorized &&
            (failure == null || code == 404 || code == 409)) {
          final restart = await StaleMeetupResultDialog.show(context);
          if (restart && _isCurrent) {
            if (_compact) {
              _showGroupFilters();
            } else {
              _search.restart();
            }
          }
        } else if (failure != null && _search.authorized) {
          context.showSnack(
            FailureMessageMapper.localize(failure, context.l10n),
          );
        }
        return;
      }
      final groupId = widget.groupId;
      final group = groupId == null
          ? null
          : context.read<GroupsProvider>().findById(groupId);
      if (groupId != null && group == null) return;
      final handoff = MeetupResultHandoffModel(
        sessionId: _search.id,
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

  Future<void> _showDetails(String calculationId, String placeId) async {
    final search = _search;
    final results = search.currentResults;
    final session = search.session;
    final account = _account;
    if (!search.canUsePlaces ||
        results == null ||
        session == null ||
        account == null) {
      return;
    }
    final row = results.recommendations
        .where(
          (row) =>
              row.place.id == placeId && row.discoveryBatchId == calculationId,
        )
        .firstOrNull;
    if (row == null) return;

    _showingPlaceDetails = true;
    try {
      await Get.to(
        () => DiscoverPlaceDetailsPage(
          placeId: placeId,
          initialPlace: row.place,
          overviewExtra: MeetupTransportationSection(
            search: search,
            account: account,
            expiresAt: session.expiresAt,
            request: (
              sessionId: session.id,
              calculationId: calculationId,
              placeId: placeId,
              inputVersion: results.inputVersion,
            ),
          ),
        ),
      );
    } finally {
      _showingPlaceDetails = false;
      if (mounted) search.setActive(_active);
    }
  }

  Future<void> _selectForVoting() async {
    if (!_isCurrent || _showingGroupSheet) return;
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
    final Set<String>? ids;
    if (_compact) _showingGroupSheet = true;
    try {
      ids = await MeetupVenueSelectionSheet.show(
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
    } finally {
      if (_compact) {
        _showingGroupSheet = false;
        if (mounted) _sessionSearch?.setActive(_active);
      }
    }
    if (ids != null && _isCurrent) await _use(calculation, ids);
  }

  @override
  void dispose() {
    if (widget.groupId case final groupId?) {
      _map.removeListener(_synchronizeExploration);
      _groups?.closeGroup(groupId);
      _sync.releaseRealtime(this);
    }
    _sync.removeListener(_syncChanged);
    _auth.removeListener(_accountChanged);
    _sessionLoader?.dispose();
    _sessionLoader = null;
    _sessionSearch?.dispose();
    _options.dispose();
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
      ChangeNotifierProvider<MeetupSearchProvider?>.value(
        value: _sessionSearch,
      ),
      ChangeNotifierProvider.value(value: _options),
      ChangeNotifierProvider.value(value: _map),
      ChangeNotifierProvider.value(value: _selection),
      ChangeNotifierProvider.value(value: _pins),
      ListenableProvider.value(value: _exploration),
    ],
    child: _compact
        ? Scaffold(
            appBar: SmartMeetAppBar(onParticipants: _participants),
            body: Stack(
              fit: StackFit.expand,
              children: [
                const SmartMeetupMapCanvas(compact: true, groupMap: true),
                GroupMeetupMapOverlays(
                  preferences: _draft,
                  editing: _editing,
                  preparationFailed: _sessionFailure,
                  offline: _sync.status == SyncStatus.offline,
                  onPrepare: _prepareAgain,
                  onEditFilters: _showGroupFilters,
                  onFilter: _editGroupFilter,
                  onStart: _startGroupSearch,
                  onParticipants: _participants,
                  onLocations: _openLocations,
                  onVoting: _selectForVoting,
                  selectionLimit: widget.selectionLimit ?? 5,
                  selecting: widget.selectionLimit != null,
                  onOuting: (pick) => _use(pick.calculationId, {pick.placeId}),
                  onDetails: (pick) =>
                      _use(pick.calculationId, {pick.placeId}, details: true),
                ),
              ],
            ),
          )
        : StandaloneMeetupResultsLayout(
            groupId: widget.groupId,
            onFilters: _filters,
            onList: () => _view(true),
            onMap: () => _view(false),
            listView: _listView,
            sheet: _sheet,
            onSheetMinimum: (size) => _minimumSheetSize = size,
            onUse: (calculation, ids) => _use(calculation, ids),
            onDetails: (pick) =>
                _use(pick.calculationId, {pick.placeId}, details: true),
            onVoting: _selectForVoting,
            selectionLimit: widget.selectionLimit ?? 5,
          ),
  );
}
