import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/realtime_route.dart';
import 'package:yalla_5roga/features/chat/presentation/pages/outing_chat_page.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_activity_list.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_page_chrome.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';

/// Cairo Nightlife redesigned navigation into the current group's outing chats,
/// active votes, and outings.
class GroupActivityPage extends StatefulWidget {
  const GroupActivityPage({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.kind,
  });

  final String groupId;
  final String groupName;
  final GroupActivityKind kind;

  @override
  State<GroupActivityPage> createState() => _GroupActivityPageState();
}

class _GroupActivityPageState extends State<GroupActivityPage>
    with RealtimeRoute<GroupActivityPage> {
  @override
  String get realtimeGroupId => widget.groupId;
  String? _opening;

  Future<void> _open(String id) async {
    final provider = context.read<OutingsProvider>();
    if (_opening != null) return;
    var outing = provider.findById(id);
    if (outing == null) {
      setState(() => _opening = id);
      await provider.refreshLifecycle(outingId: id, forceRefresh: true);
      if (!mounted) return;
      setState(() => _opening = null);
      outing = provider.findById(id);
    }
    if (outing == null ||
        provider.isUnavailable(id) ||
        outing.groupId != widget.groupId) {
      AppSnackBar.showError(context.l10n.notificationTargetUnavailable);
      return;
    }
    final Outing target = outing;
    if (widget.kind == GroupActivityKind.chat) {
      Get.to(() => OutingChatPage(event: target));
    } else {
      Get.to(
        () => EventPage(
          event: target,
          initialSection: widget.kind == GroupActivityKind.voting
              ? OutingDetailsSection.placeVoting
              : null,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsProvider>();
    final provider = context.watch<OutingsProvider>();
    final chat = context.watch<OutingChatProvider?>();
    final l10n = context.l10n;
    final kind = widget.kind;
    final title = switch (kind) {
      GroupActivityKind.chat => l10n.groupChatThreads,
      GroupActivityKind.outing => l10n.groupActivityOutings,
      GroupActivityKind.voting => l10n.groupActivityVotes,
    };
    final group = groups.listedGroup(widget.groupId);
    final avatars =
        group?.acceptedRoster
            .take(4)
            .map((m) => m.avatar)
            .toList(growable: false) ??
        const <String>[];

    final listed = switch (kind) {
      GroupActivityKind.chat => provider.forGroup(widget.groupId),
      GroupActivityKind.outing => provider.forGroup(widget.groupId),
      GroupActivityKind.voting => provider.activeVotes.where(
        (outing) => outing.groupId == widget.groupId,
      ),
    };
    final activityItems = groups
        .activityItems(widget.groupId)
        .where(
          (item) => switch (kind) {
            GroupActivityKind.chat => item.messages > 0,
            GroupActivityKind.outing => item.unseenOuting,
            GroupActivityKind.voting => item.votingRound != null,
          },
        );
    final unreadByOuting = <String, int>{
      for (final item in activityItems) item.outingId: item.messages,
    };
    final titles = <String, String>{
      for (final item in activityItems) item.outingId: item.title,
      for (final outing in listed) outing.id: outing.title,
    };
    final byId = <String, Outing>{
      for (final outing in listed) outing.id: outing,
    };

    final rows = group == null
        ? const <GroupActivityRowItem>[]
        : [
            for (final entry in titles.entries)
              GroupActivityRowItem(
                outingId: entry.key,
                title: entry.value,
                kind: kind,
                subtitle: _subtitleFor(byId[entry.key], widget.groupName),
                unreadCount: kind == GroupActivityKind.chat
                    ? (chat?.unreadFor(entry.key) ??
                          unreadByOuting[entry.key] ??
                          0)
                    : 0,
                memberAvatars: avatars,
              ),
          ];

    return GroupPageBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: GroupPageAppBar(title: title),
        body: Center(
          child: GroupActivityList(
            items: rows,
            openingId: _opening,
            onOpen: _open,
          ),
        ),
      ),
    );
  }

  String _subtitleFor(Outing? outing, String fallbackGroupName) {
    if (outing == null) return fallbackGroupName;
    final parts = [
      if (outing.location?.name.trim().isNotEmpty ?? false)
        outing.location!.name.trim(),
      if (outing.date.trim().isNotEmpty) outing.date.trim(),
    ];
    return parts.isEmpty ? fallbackGroupName : parts.join(' · ');
  }
}
