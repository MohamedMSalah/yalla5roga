import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/core/widgets/group_page_app_bar.dart';
import 'package:yalla_5roga/core/widgets/group_page_menu_action.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/pages/location_privacy_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';

import '../../domain/entities/meetup_result_handoff_model.dart';
import '../../domain/entities/meetup_session.dart';
import '../../domain/entities/standalone_participant.dart';
import '../../domain/repositories/smart_meetup_repository.dart';
import '../../domain/smart_meetup_realtime.dart';
import '../providers/smart_meetup_provider.dart';
import '../widgets/manual_participant_card.dart';
import '../widgets/manual_participant_editor.dart';
import '../widgets/meetup_information_sheet.dart';
import '../widgets/meetup_entry_selector.dart';
import '../widgets/smart_meetup_realtime_route.dart';
import 'smart_meetup_map_page.dart';

import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/quick_meetup_search_footer.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/quick_meetup_planning_list.dart';

class QuickMeetupPage extends StatefulWidget {
  const QuickMeetupPage({super.key, this.selectionLimit});

  final int? selectionLimit;

  @override
  State<QuickMeetupPage> createState() => _QuickMeetupPageState();
}

class _QuickMeetupPageState extends State<QuickMeetupPage>
    with WidgetsBindingObserver, SmartMeetupRealtimeRoute<QuickMeetupPage> {
  final _map = YallaMapController();
  late final SmartMeetupProvider _meetup;
  late final AuthProvider _auth;
  late final AppSyncProvider _sync;
  late SyncStatus _syncStatus;
  List<PersonalMapMarker> _markers = const [];

  Future<void> _openResults(MeetupSession session) async {
    final owner = _auth.user?.id;
    final selected = await Get.to<MeetupResultHandoffModel>(
      () => SmartMeetupMapPage(
        session: session,
        options: _meetup.preferences.options,
        selectionLimit: widget.selectionLimit,
      ),
    );
    if (mounted && owner == _auth.user?.id && selected != null) {
      Navigator.of(context).pop(selected);
    }
  }

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>()..addListener(_accountChanged);
    _sync = context.read<AppSyncProvider>()..addListener(_syncChanged);
    _syncStatus = _sync.status;
    _meetup = SmartMeetupProvider.standalone(
      context.read<SmartMeetupRepository>(),
      _auth.user?.id,
      realtime: context.read<SmartMeetupRealtime>(),
    )..addListener(_sessionChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_meetup.open());
    });
  }

  void _accountChanged() =>
      _meetup.accountChanged(_auth.isAuthenticated ? _auth.user?.id : null);

  void _syncChanged() {
    final previous = _syncStatus;
    _syncStatus = _sync.status;
    if (previous == SyncStatus.offline && _syncStatus != SyncStatus.offline) {
      _meetup.requestReload();
    }
  }

  @override
  void setMeetupRouteActive(bool active) => _meetup.setActive(active);

  void _sessionChanged() {
    final session = _meetup.session;
    final expires = session?.status == MeetupSessionStatus.active
        ? session?.expiresAt
        : null;
    final active =
        _meetup.snapshotIsCurrent &&
        (expires?.isAfter(DateTime.now()) ?? false);
    final markers = [
      if (active)
        for (final participant in session!.standaloneParticipants)
          if (_point(participant) case final point?)
            (
              key: participant.id,
              point: point,
              icon: participant.isOwner
                  ? ManualParticipantCard.ownerIcon
                  : ManualParticipantCard.guestIcon,
              isDefault: participant.isOwner,
              catalogPlaceId: null,
            ),
    ];
    if (listEquals(_markers, markers)) return;
    _markers = markers;
    final points = markers.map((marker) => marker.point).toList();
    if (points.length == 1) {
      _map.focus(points.first, zoom: 14);
    } else if (points.isNotEmpty) {
      _map.fit(points, padding: const EdgeInsets.all(40));
    }
  }

  LatLng? _point(StandaloneParticipant participant) {
    final latitude = participant.latitude, longitude = participant.longitude;
    if (latitude == null || longitude == null) return null;
    return LatLng(latitude.clamp(-85.051129, 85.051129).toDouble(), longitude);
  }

  @override
  void dispose() {
    _auth.removeListener(_accountChanged);
    _sync.removeListener(_syncChanged);
    _meetup.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _edit([StandaloneParticipant? participant]) async {
    await AddParticipantBottomSheet.show(
      context,
      _meetup,
      participant: participant,
    );
    if (mounted && _meetup.failure != null) await _meetup.reload();
  }

  Future<void> _remove(StandaloneParticipant participant) async {
    final l10n = context.l10n;
    final confirmed = await AppAlert.confirm(
      title: l10n.meetupRemoveGuest,
      message: l10n.meetupRemoveGuestConfirmation,
      confirmText: l10n.meetupRemoveGuest,
      cancelText: l10n.cancel,
      destructive: true,
    );
    if (mounted && confirmed) await _meetup.removeParticipant(participant.id);
  }

  Future<void> _cancel() async {
    final l10n = context.l10n;
    final confirmed = await AppAlert.confirm(
      title: l10n.meetupCancel,
      message: l10n.meetupQuickCancelConfirmation,
      confirmText: l10n.meetupCancel,
      cancelText: l10n.cancel,
      destructive: true,
    );
    if (mounted && confirmed) await _meetup.cancel();
  }

  Future<void> _setup(Widget Function() page) async {
    await Get.to(page);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _meetup,
    builder: (context, _) {
      final l10n = context.l10n;
      final session = _meetup.session;
      final failure = _meetup.failure;
      final closed = _meetup.sessionIsClosed;
      return Scaffold(
        appBar: GroupPageAppBar(
          title: l10n.smartMeetup,
          directAction: GroupPageMenuAction(
            l10n.smartMeetup,
            Icons.info_outline_rounded,
            () => showMeetupInformation(context),
          ),
        ),
        bottomNavigationBar:
            session != null && _meetup.snapshotIsCurrent && !closed
            ? QuickMeetupSearchFooter(
                session: session,
                provider: _meetup,
                onPressed: () => _openResults(session),
              )
            : null,
        body: (session == null || !_meetup.snapshotIsCurrent) && failure != null
            ? AppErrorState(
                message: FailureMessageMapper.localize(failure, l10n),
                onRetry: _meetup.reload,
              )
            : RefreshIndicator(
                onRefresh: _meetup.reload,
                child: QuickMeetupPlanningList(
                  provider: _meetup,
                  session: session,
                  closed: closed,
                  map: _map,
                  markers: _markers,
                  allowGroupSwitch: widget.selectionLimit == null,
                  onGroup: () => MeetupEntrySelector.show(context),
                  onAdd: () => _edit(),
                  onEdit: _edit,
                  onRemove: _remove,
                  onCancel: _cancel,
                  onLocations: () => _setup(() => const MyLocationsPage()),
                  onPrivacy: () => _setup(() => const LocationPrivacyPage()),
                  pointFor: _point,
                ),
              ),
      );
    },
  );
}
