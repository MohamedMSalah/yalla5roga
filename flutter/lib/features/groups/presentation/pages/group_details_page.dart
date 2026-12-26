import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_scope.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/core/widgets/realtime_route.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/group_history_page.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/group_info_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_details_skeleton.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_details_widgets.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_page_background.dart';
import 'package:yalla_5roga/core/widgets/group_page_list.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/group_page_menu_action.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/lists/group_outings_list.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/shell/presentation/shell_route_navigation.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/pages/group_smart_meetup_page.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/smart_meetup_network_gate.dart';

class GroupDetailsPage extends StatefulWidget {
  const GroupDetailsPage({super.key, required this.groupId});
  final String groupId;

  @override
  State<GroupDetailsPage> createState() => _GroupDetailsPageState();
}

class _GroupDetailsPageState extends State<GroupDetailsPage>
    with RealtimeRoute<GroupDetailsPage> {
  @override
  String get realtimeGroupId => widget.groupId;

  bool _loading = true;
  bool _openingCreate = false;
  bool _openingMeetup = false;
  late final GroupsProvider _groups;

  @override
  void initState() {
    super.initState();
    _groups = context.read<GroupsProvider>()..openGroup(widget.groupId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadGroup();
    });
  }

  @override
  void dispose() {
    _groups.closeGroup(widget.groupId);
    super.dispose();
  }

  Future<void> _loadGroup({bool retry = false}) async {
    final auth = context.read<AuthProvider>();
    final account = auth.user?.id;
    setState(() => _loading = true);
    try {
      await RequestScope.run(
        () => _groups.ensureGroupLoaded(widget.groupId, forceRefresh: retry),
        origin: 'GroupDetailsPage',
        trigger: retry ? 'manual_refresh' : 'navigation',
      );
      if (retry &&
          mounted &&
          account == auth.user?.id &&
          _participatingGroup() != null) {
        await context.read<OutingsProvider>().load(forceRefresh: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Group? _participatingGroup() {
    final group = _groups.findById(widget.groupId);
    final account = context.read<AuthProvider>().user?.id;
    return group != null && _groups.canParticipate(group, account)
        ? group
        : null;
  }

  Future<void> _createOuting() async {
    final group = _participatingGroup();
    if (_openingCreate || group == null) return;
    _openingCreate = true;
    try {
      await Get.to(() => CreateOutingPage(group: group));
    } finally {
      _openingCreate = false;
    }
  }

  void _showOutings(GroupOutingsSection section) {
    if (_participatingGroup() == null) return;
    Get.to(() => GroupHistoryPage(groupId: widget.groupId, section: section));
  }

  Future<void> _openMeetup() async {
    if (_openingMeetup || _participatingGroup() == null) return;
    _openingMeetup = true;
    final auth = context.read<AuthProvider>();
    final account = auth.user?.id;
    try {
      if (!await requireSmartMeetupNetwork(context) ||
          !mounted ||
          account != auth.user?.id ||
          _participatingGroup() == null) {
        return;
      }
      await Get.to(() => GroupSmartMeetupPage(groupId: widget.groupId));
    } finally {
      _openingMeetup = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accountId = context.select(
      (AuthProvider provider) => provider.user?.id,
    );
    final group = context.select<GroupsProvider, Group?>(
      (provider) =>
          accountId == null ? null : provider.findById(widget.groupId),
    );
    final canParticipate =
        group != null && _groups.canParticipate(group, accountId);

    return GroupPageBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        bottomNavigationBar: ShellRouteNavigation(section: 1, l10n: l10n),
        appBar: GroupDetailsAppBar(
          title: l10n.groupDetails,
          toolbarHeight:
              (MediaQuery.textScalerOf(context).scale(AppTypography.heading) *
                          2 +
                      AppSpacing.lg)
                  .clamp(64.0, double.infinity),
          directAction: group == null
              ? null
              : GroupPageMenuAction(
                  l10n.groupInfo,
                  Icons.settings_outlined,
                  () => Get.to(() => GroupInfoPage(groupId: group.id)),
                ),
        ),
        body: Column(
          children: [
            const GroupDetailsOfflineStatus(),
            Expanded(
              child: group == null
                  ? _loading
                        ? const GroupDetailsSkeleton()
                        : SafeArea(
                            top: false,
                            child: AppErrorState(
                              message: l10n.dataLoadFailed,
                              onRetry: () => _loadGroup(retry: true),
                            ),
                          )
                  : RefreshIndicator(
                      onRefresh: () => _loadGroup(retry: true),
                      child: GroupPageList(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Selector<OutingsProvider, int?>(
                            selector: (_, provider) {
                              if (!canParticipate) return null;
                              final counts = provider.groupOutingCounts;
                              if (counts != null) return counts[group.id] ?? 0;
                              return group.outingCount > 0
                                  ? group.outingCount
                                  : null;
                            },
                            builder: (context, count, _) => GroupHeroCard(
                              group: group,
                              memberCount: group.acceptedMemberCount,
                              outingCount: count,
                              role: canParticipate
                                  ? _groups.roleLabel(group.cuserRole, l10n)
                                  : null,
                              roleIcon: group.cuserRole == GroupRole.owner
                                  ? Icons.shield_outlined
                                  : Icons.person_outline_rounded,
                            ),
                          ),
                          if (canParticipate) ...[
                            AppSpacing.compact.w.gapH,
                            GroupActionsRow(
                              onCreate: _createOuting,
                              onMeetup: _openMeetup,
                            ),
                            if (group.pendingMembers.isNotEmpty) ...[
                              AppSpacing.compact.w.gapH,
                              _PendingInvitationsBanner(
                                pendingCount: group.pendingMembers.length,
                                hasUnregistered: group.pendingMembers.any(
                                  (m) =>
                                      m.isRegistered == false &&
                                      (m.phone?.isNotEmpty ?? false),
                                ),
                                onView: () => Get.to(
                                  () => GroupInfoPage(
                                    groupId: group.id,
                                    focusMembers: true,
                                  ),
                                ),
                                onReshare: () {
                                  final user = context
                                      .read<AuthProvider>()
                                      .user;
                                  _groups.sharePendingUnregisteredInvites(
                                    group: group,
                                    inviterName:
                                        user?.name ?? l10n.guestFallback,
                                  );
                                },
                              ),
                            ],
                            ActiveVotesSection(
                              group: group,
                              onCreate: _createOuting,
                              onSeeAll: () =>
                                  _showOutings(GroupOutingsSection.activeVotes),
                            ),
                            UpcomingOutingsSection(
                              group: group,
                              onSeeAll: () =>
                                  _showOutings(GroupOutingsSection.upcoming),
                            ),
                          ] else if (_loading) ...[
                            AppSpacing.compact.w.gapH,
                            const AppShimmer(
                              child: ShimmerBone(
                                width: double.infinity,
                                height: AppSizes.touchTarget,
                                radius: AppRadii.sheet,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingInvitationsBanner extends StatelessWidget {
  const _PendingInvitationsBanner({
    required this.pendingCount,
    required this.hasUnregistered,
    required this.onView,
    required this.onReshare,
  });

  final int pendingCount;
  final bool hasUnregistered;
  final VoidCallback onView;
  final VoidCallback onReshare;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return AppCard(
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.mail_outline, color: palette.warning, size: 20),
              8.gapW,
              Expanded(
                child: Text(
                  '${l10n.pendingInvitationsTitle} (${l10n.n(pendingCount)})',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: onView,
                child: Text(l10n.seeAll),
              ),
            ],
          ),
          if (hasUnregistered)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: onReshare,
                icon: Icon(
                  Icons.share_outlined,
                  size: 16,
                  color: palette.brandStrong,
                ),
                label: Text(l10n.reshareOnWhatsApp),
              ),
            ),
        ],
      ),
    );
  }
}
