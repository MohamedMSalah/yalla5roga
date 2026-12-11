import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/animations/flying_item_animator.dart';
import 'package:yalla_5roga/core/cache/offline_snapshots.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/route_preview/presentation/pages/route_preview_page.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';
import 'package:yalla_5roga/features/starting_location/presentation/widgets/starting_location_editor.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/departure_reminder_card.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_hero.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/planning_cover.dart';
import 'package:yalla_5roga/core/widgets/realtime_route.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/chat/presentation/pages/outing_chat_page.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_place_details_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/edit_outing_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_arrivals_section.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_attendance_widget.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_going_sheet.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_location_section.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_management_actions.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_overview.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_vote_widget.dart';

import 'package:yalla_5roga/core/utils/viewport_visibility.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_gallery.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/about_outing_card.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_skeleton.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_app_bar.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_participant_actions.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_manual_invites.dart';

enum OutingDetailsSection { placeVoting, attendance }

class EventPage extends StatefulWidget {
  const EventPage({
    super.key,
    required this.event,
    this.coverHeroTag,
    this.createdVotingDeadline,
    this.initialSection,
    this.manualWhatsAppUrls = const [],
  });

  final Outing event;
  final DateTime? createdVotingDeadline;
  final OutingDetailsSection? initialSection;
  final List<String> manualWhatsAppUrls;

  /// Hero tag of the card thumbnail that opened this page; null for deep
  /// links, notifications and post-create navigation (no source image).
  final String? coverHeroTag;

  @override
  State<EventPage> createState() => _EventPageState();
}

class _EventPageState extends State<EventPage>
    with
        SingleTickerProviderStateMixin,
        RealtimeRoute<EventPage>,
        WidgetsBindingObserver {
  @override
  String get realtimeOutingId => widget.event.id;

  final _coverKey = GlobalKey();
  final _detailsActivityKey = GlobalKey();
  final _votingActivityKey = GlobalKey();
  final _activityScroll = ScrollController();
  bool _viewCheckQueued = false;
  bool _detailsReported = false;
  int? _lastReportedRound;

  void _scheduleActivityViewCheck() {
    if (_viewCheckQueued) return;
    _viewCheckQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _viewCheckQueued = false;
      if (!mounted ||
          !_sameAccount ||
          ModalRoute.isCurrentOf(context) == false ||
          ModalRoute.of(context)?.animation?.status ==
              AnimationStatus.forward ||
          (WidgetsBinding.instance.lifecycleState != null &&
              WidgetsBinding.instance.lifecycleState !=
                  AppLifecycleState.resumed)) {
        return;
      }
      final provider = context.read<OutingsProvider>();
      final outing = provider.findById(widget.event.id);
      if (outing == null ||
          provider.isUnavailable(outing.id) ||
          outing.createdById == _accountId ||
          outing.groupId == null) {
        return;
      }
      final groups = context.read<GroupsProvider>();
      if (groups.listedGroup(outing.groupId!) == null) return;

      if (!_detailsReported &&
          intersectsViewport(_detailsActivityKey.currentContext)) {
        _detailsReported = true;
        unawaited(
          groups.recordActivityView(
            GroupActivityView(
              kind: GroupActivityKind.outing,
              outingId: outing.id,
              groupId: outing.groupId,
            ),
          ),
        );
      }
      final round = provider.roundNumberFor(outing.id);
      if (round != _lastReportedRound &&
          provider.hasDisplayableVotingRound(outing) &&
          intersectsViewport(_votingActivityKey.currentContext)) {
        _lastReportedRound = round;
        unawaited(
          groups.recordActivityView(
            GroupActivityView(
              kind: GroupActivityKind.voting,
              outingId: outing.id,
              groupId: outing.groupId,
              round: round,
            ),
          ),
        );
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleActivityViewCheck();
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  final _initialSectionKey = GlobalKey();
  final _bookmarkKey = GlobalKey();

  Animation<double>? _routeAnimation;
  AnimationStatusListener? _routeListener;
  late final AnimationController _bookmarkBounce;
  var _saving = false;
  var _deleting = false;
  var _loadingDetails = true;
  var _initialScrollQueued = false;
  late final String? _accountId;

  bool get _sameAccount =>
      _accountId != null && context.read<AuthProvider>().user?.id == _accountId;
  OutingsProvider? _openOutingProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activityScroll.addListener(_scheduleActivityViewCheck);
    _accountId = context.read<AuthProvider>().user?.id;
    _openOutingProvider = context.read<OutingsProvider>()
      ..openOuting(widget.event.id);
    _bookmarkBounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshAfterPush();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _activityScroll.dispose();
    _openOutingProvider?.closeOuting(widget.event.id);
    FlyingItemAnimator.cancel();
    _bookmarkBounce.dispose();
    _stopRouteListener();
    super.dispose();
  }

  void _stopRouteListener() {
    final animation = _routeAnimation;
    final listener = _routeListener;
    if (animation != null && listener != null) {
      animation.removeStatusListener(listener);
    }
    _routeAnimation = null;
    _routeListener = null;
  }

  /// Wait until the GetX / Hero push has landed. Refreshing on the first
  /// frame rebuilds IndexedStack source Heroes mid-flight and skips frames.
  void _refreshAfterPush() {
    if (!mounted) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      unawaited(_refreshLifecycle());
      return;
    }
    _routeAnimation = animation;
    _routeListener = (status) {
      if (status != AnimationStatus.completed) return;
      _stopRouteListener();
      _scheduleActivityViewCheck();
      WidgetsBinding.instance.ensureVisualUpdate();
      unawaited(_refreshLifecycle());
    };
    animation.addStatusListener(_routeListener!);
  }

  Future<void> _refreshLifecycle() async {
    if (!mounted || !_sameAccount) return;
    if (!_loadingDetails) setState(() => _loadingDetails = true);
    final outings = context.read<OutingsProvider>();
    final changed = await OfflineSnapshots.preview(
      () => outings.refreshLifecycle(outingId: widget.event.id),
    );
    if (!mounted || !_sameAccount) return;
    if (changed) setState(() => _loadingDetails = false);
    await outings.refreshLifecycle(
      outingId: widget.event.id,
      forceRefresh: true,
    );
    if (!mounted || !_sameAccount || outings.isUnavailable(widget.event.id)) {
      return;
    }
    await outings.loadGuests(widget.event.id);
    if (mounted && _loadingDetails) setState(() => _loadingDetails = false);
  }

  Future<void> _delete(Outing outing) async {
    if (_deleting || !_ownsOuting(outing.id)) return;
    final l10n = context.l10n;
    final confirmed = await AppAlert.confirm(
      title: l10n.deleteOutingTitle,
      message: l10n.deleteOutingBody,
      confirmText: l10n.deleteOuting,
      cancelText: l10n.cancel,
      destructive: true,
    );
    if (!mounted || !confirmed || _deleting || !_ownsOuting(outing.id)) return;
    final saved = context.read<SavedOutingsProvider>();
    setState(() => _deleting = true);
    final deleted = await context.read<OutingsProvider>().delete(outing.id);
    if (mounted && _sameAccount && deleted) {
      saved.removeDeletedOuting(outing.id);
    }
    if (!mounted) return;
    setState(() => _deleting = false);
    if (deleted && _sameAccount) {
      Navigator.of(context).pop();
      AppSnackBar.show(l10n.outingDeleted);
    }
  }

  bool _ownsOuting(String id) {
    if (!_sameAccount) return false;
    return context.read<OutingsProvider>().findById(id)?.createdById ==
        _accountId;
  }

  Future<void> _cancel(Outing outing) async {
    final l10n = context.l10n;
    if (!await AppAlert.confirm(
      title: l10n.cancelOuting,
      message: l10n.cancelOutingPrompt,
      confirmText: l10n.cancelOuting,
      cancelText: l10n.cancel,
      destructive: true,
    )) {
      return;
    }
    if (!mounted || !_ownsOuting(outing.id)) return;
    final store = context.read<OutingsProvider>();
    if (!_editable(store.findById(outing.id)!) || store.isManaging(outing.id)) {
      return;
    }
    final ok = await store.cancel(outing.id);
    if (mounted && _sameAccount) {
      AppSnackBar.show(
        ok ? l10n.changesSaved : store.errorMessage ?? l10n.tryAgain,
      );
    }
  }

  bool _editable(Outing outing) =>
      outing.status != OutingStatus.past &&
      outing.status != OutingStatus.cancelled;

  void _scheduleInitialScroll() {
    if (_initialScrollQueued || widget.initialSection == null) return;
    _initialScrollQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _initialSectionKey.currentContext;
      if (target != null) Scrollable.ensureVisible(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final id = widget.event.id;
    final userId = context.select((AuthProvider auth) => auth.user?.id);
    final style = OutingInfoStyle(context);
    final details = context.select(
      (OutingsProvider store) => (
        outing: store.findById(id),
        unavailable: store.isUnavailable(id),
        tied: store.isTied(id),
        round: store.roundNumberFor(id),
        eligible: store.isAttendanceParticipant(id, userId),
        participantCount: store.attendanceParticipantCount(id),
        invitation: userId == null ? null : store.invitationStatus(id, userId),
        busy: store.isManaging(id),
      ),
    );

    final available =
        userId != null && userId == _accountId && !details.unavailable;
    final live = available ? details.outing : null;
    final owner = live != null && live.createdById == userId;
    final eligible = live != null && details.eligible;
    final canOpenGroup =
        live != null &&
        userId != null &&
        context.select((GroupsProvider groups) {
          final group = groups.findById(live.groupId ?? '');
          return group?.isOwner == true ||
              group?.memberById(userId)?.isPending == false;
        });
    final invited = details.invitation == 'pending';
    final participant =
        live != null &&
        (eligible || owner || canOpenGroup || details.invitation == 'accepted');
    final bookmarked = context.select(
      (SavedOutingsProvider saved) => saved.isSaved(id),
    );

    // The route argument can be a shallow notification placeholder. Wait for
    // account-scoped details before exposing actions or showing its title.
    final loading = available && live == null && _loadingDetails;
    final showCoverDuringPush =
        loading && widget.coverHeroTag != null && widget.event.image.isNotEmpty;
    final title =
        live?.title ??
        (showCoverDuringPush ? widget.event.title : l10n.wizardDetails);
    final tied = live?.status == OutingStatus.voting && details.tied;
    bool canViewDetails(BuildContext routeContext) {
      final uid = routeContext.select((AuthProvider auth) => auth.user?.id);
      final authorized = routeContext.select(
        (OutingsProvider store) =>
            store.findById(id) != null && !store.isUnavailable(id),
      );
      return uid == userId && authorized;
    }

    final location =
        live != null &&
            !tied &&
            live.status != OutingStatus.voting &&
            live.status != OutingStatus.draft
        ? live.location
        : null;
    final placeId = location?.placeId;
    final actionsDisabled = _deleting || _saving || details.busy;
    final canEdit = owner && _editable(live);
    if (live != null) {
      _scheduleInitialScroll();
      _scheduleActivityViewCheck();
    }

    final page = Scaffold(
      backgroundColor: style.dark
          ? const Color(0xFF16121C)
          : context.palette.brandSoft,
      appBar: OutingInfoAppBar(
        title: title,
        toolbarHeight: (MediaQuery.textScalerOf(context).scale(20) + 12).clamp(
          54.0,
          76.0,
        ),
        participant: participant,
        owner: owner,
        bookmarked: bookmarked,
        bookmarkBounce: _bookmarkBounce,
        bookmarkKey: _bookmarkKey,
        saving: _saving,
        onBookmark: () {
          if (!_deleting) _toggleSaved(context, live!);
        },
        actionsDisabled: actionsDisabled,
        canEdit: canEdit,
        onAction: (action) => _handleAction(id, action),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: style.background),
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
              child: SingleChildScrollView(
                controller: _activityScroll,
                padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 22),
                child: live == null
                    ? loading
                          ? OutingInfoSkeleton(
                              cover: showCoverDuringPush
                                  ? _heroCover(
                                      widget.event,
                                      widget.event.image,
                                      128,
                                    )
                                  : null,
                            )
                          : Column(
                              children: [
                                AppEmptyState(
                                  icon: Icons.event_busy_outlined,
                                  message: l10n.dataLoadFailed,
                                ),
                                if (available)
                                  TextButton(
                                    onPressed: _refreshLifecycle,
                                    child: Text(l10n.tryAgain),
                                  ),
                              ],
                            )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutingOverview(
                            key: _detailsActivityKey,
                            outing: live,
                            cover: OutingInfoGallery(
                              key: ValueKey((
                                id,
                                placeId,
                                live.status,
                                tied,
                                details.round,
                              )),
                              placeId: placeId,
                              outing: live,
                              coverUrl: context
                                  .read<OutingsProvider>()
                                  .coverImageFor(live),
                              optionImages:
                                  location == null &&
                                      live.status == OutingStatus.voting
                                  ? context
                                        .read<OutingsProvider>()
                                        .optionImagesFor(live, tied)
                                  : const [],
                              heroCover: _heroCover,
                              canView: canViewDetails,
                            ),
                            tied: tied,
                            participantCount: eligible
                                ? details.participantCount
                                : null,
                            canOpenGroup: canOpenGroup,
                          ),
                          if (widget.createdVotingDeadline case final deadline?
                              when live.status == OutingStatus.voting &&
                                  !tied &&
                                  details.round == 1) ...[
                            const SizedBox(height: 12),
                            Text(
                              l10n.votingDeadlineSummary(deadline),
                              style: style.type(13),
                            ),
                          ],
                          if (widget.initialSection ==
                                  OutingDetailsSection.placeVoting &&
                              live.status == OutingStatus.voting)
                            SizedBox.shrink(key: _initialSectionKey),
                          if (live.status == OutingStatus.voting)
                            const SizedBox(height: 12),
                          OutingVoteWidget(
                            key: _votingActivityKey,
                            outing: live,
                            canParticipate: participant,
                          ),
                          const SizedBox(height: 12),
                          OutingAttendanceWidget(
                            key:
                                widget.initialSection ==
                                    OutingDetailsSection.attendance
                                ? _initialSectionKey
                                : null,
                            outing: live,
                            userId: userId!,
                            onRetry: !_loadingDetails && !eligible && !invited
                                ? _refreshLifecycle
                                : null,
                          ),

                          if (participant) ...[
                            const SizedBox(height: 12),
                            OutingArrivalsSection(
                              key: ValueKey((id, userId)),
                              outing: live,
                              userId: userId,
                            ),
                          ],
                          const SizedBox(height: 12),
                          OutingLocationSection(
                            key:
                                widget.initialSection ==
                                        OutingDetailsSection.placeVoting &&
                                    live.status != OutingStatus.voting
                                ? _initialSectionKey
                                : null,
                            location: location,
                            canView: canViewDetails,
                          ),

                          if (participant &&
                              _editable(live) &&
                              live.scheduledAt != null) ...[
                            const SizedBox(height: 12),
                            if (live.status == OutingStatus.confirmed &&
                                live.scheduledAt!.isAfter(DateTime.now()))
                              OutingDepartureReminderSection(
                                outingId: live.id,
                                revision: (
                                  live.scheduledAt,
                                  location?.latitude,
                                  location?.longitude,
                                  placeId,
                                ),
                              )
                            else
                              StartingLocationEditor(
                                scope: (
                                  context: StartingLocationContext.outing,
                                  id: live.id,
                                ),
                              ),
                          ],
                          if (participant) ...[
                            const SizedBox(height: 10),
                            OutingParticipantActions(
                              onChat: _deleting
                                  ? null
                                  : () => _openChat(context, live),
                              onRoutePreview:
                                  live.status == OutingStatus.confirmed &&
                                      _editable(live) &&
                                      live.scheduledAt != null &&
                                      location?.hasCoordinates == true
                                  ? () => _openRoutePreview(live)
                                  : null,
                              onDirections: location?.hasCoordinates == true
                                  ? () => openOutingVenue(context, location!)
                                  : null,
                              onParticipants: eligible
                                  ? () => OutingGoingSheet.show(
                                      live,
                                      viewerId: userId,
                                    )
                                  : null,
                              participantCount: details.participantCount,
                              onPlaceDetails:
                                  placeId != null && placeId.isNotEmpty
                                  ? () => Get.to(
                                      () => DiscoverPlaceDetailsPage(
                                        placeId: placeId,
                                      ),
                                    )
                                  : null,
                            ),
                          ],
                          if (widget.manualWhatsAppUrls.isNotEmpty &&
                              owner) ...[
                            const SizedBox(height: 12),
                            OutingManualInvites(
                              urls: widget.manualWhatsAppUrls,
                              onOpen: _openManualInvite,
                            ),
                          ],
                          if (owner || invited)
                            OutingManagementActions(
                              outing: live,
                              userId: userId,
                            ),
                          const SizedBox(height: 13),
                          const AboutOutingCard(),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    return PopScope(canPop: !_deleting, child: page);
  }

  Widget _heroCover(Outing outing, String url, double height) => KeyedSubtree(
    key: _coverKey,
    child: AppHero(
      tag: url == widget.event.image ? widget.coverHeroTag : null,
      url: url,
      radius: 18,
      child: PlanningCover(
        url: url,
        art: outing.occasion.coverArt,
        width: double.infinity,
        height: height,
        radius: 18,
      ),
    ),
  );

  void _handleAction(String id, OutingInfoAction action) {
    if (!_ownsOuting(id)) return;
    final current = context.read<OutingsProvider>().findById(id)!;
    if (action != OutingInfoAction.delete && !_editable(current)) {
      return;
    }
    switch (action) {
      case OutingInfoAction.edit:
        Get.to(() => EditOutingPage(outing: current));
      case OutingInfoAction.cancel:
        _cancel(current);
      case OutingInfoAction.delete:
        _delete(current);
    }
  }

  void _openRoutePreview(Outing outing) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RoutePreviewPage(
          target: (
            scope: (context: StartingLocationContext.outing, id: outing.id),
            recommendation: null,
          ),
        ),
      ),
    );
  }

  Future<void> _openManualInvite(String url) async {
    final l10n = context.l10n;
    if (!await AppLauncher.openWhatsAppUrl(url) && mounted && _sameAccount) {
      AppSnackBar.show(l10n.couldNotOpenLink);
    }
  }

  void _openChat(BuildContext context, Outing live) {
    if (!_sameAccount) return;
    if (!live.canOpenChat) {
      AppSnackBar.show(context.l10n.chatNeedsSuggestion);
      return;
    }
    Get.to(() => OutingChatPage(event: live));
  }

  Future<void> _toggleSaved(BuildContext context, Outing live) async {
    if (_saving || !_sameAccount || FlyingItemAnimator.isFlying) return;
    setState(() => _saving = true);
    final added = await context.read<SavedOutingsProvider>().toggle(live);
    if (!context.mounted || !_sameAccount) return;
    setState(() => _saving = false);

    if (added == null) {
      AppSnackBar.showError(context.l10n.unexpectedError);
      return;
    }

    if (added) {
      final coverUrl = context.read<OutingsProvider>().coverImageFor(live);
      if (coverUrl.trim().isNotEmpty) {
        unawaited(
          FlyingItemAnimator.fly(
            context: context,
            sourceKey: _coverKey,
            targetKey: _bookmarkKey,
            imageUrl: coverUrl,
            borderRadius: 24.r,
            duration: AppMotion.reduce(context)
                ? Duration.zero
                : const Duration(milliseconds: 700),
            onArrived: _bounceBookmark,
          ),
        );
      } else {
        _bounceBookmark();
      }
    }

    AppSnackBar.show(
      added ? context.l10n.outingSaved : context.l10n.outingRemoved,
    );
  }

  void _bounceBookmark() {
    if (!mounted || AppMotion.reduce(context)) return;
    _bookmarkBounce
      ..stop()
      ..forward(from: 0);
  }
}
