import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/realtime_route.dart';
import 'package:yalla_5roga/features/chat/presentation/pages/outing_chat_page.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';

/// Navigation into the current group's existing outing-scoped activities.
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
    final l10n = context.l10n;
    final kind = widget.kind;
    final title = switch (kind) {
      GroupActivityKind.chat => l10n.groupChatThreads,
      GroupActivityKind.outing => l10n.groupActivityOutings,
      GroupActivityKind.voting => l10n.groupActivityVotes,
    };
    final listed = switch (kind) {
      GroupActivityKind.chat => provider.forGroup(widget.groupId),
      GroupActivityKind.outing => provider.forGroup(widget.groupId),
      GroupActivityKind.voting => provider.activeVotes.where(
        (outing) => outing.groupId == widget.groupId,
      ),
    };
    final items = groups
        .activityItems(widget.groupId)
        .where(
          (item) => switch (kind) {
            GroupActivityKind.chat => item.messages > 0,
            GroupActivityKind.outing => item.unseenOuting,
            GroupActivityKind.voting => item.votingRound != null,
          },
        );
    final authorized = groups.listedGroup(widget.groupId) != null;
    final rows = <String, String>{
      for (final item in items) item.outingId: item.title,
      for (final outing in listed) outing.id: outing.title,
    };
    return Scaffold(
      appBar: AppPageBar(title: title, subtitle: widget.groupName),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
          child: !authorized || rows.isEmpty
              ? AppEmptyState(
                  icon: Icons.event_available_outlined,
                  message: l10n.notificationTargetUnavailable,
                )
              : ListView(
                  padding: Responsive.pagePadding(),
                  children: [
                    for (final entry in rows.entries)
                      ListTile(
                        title: Text(l10n.digits(entry.value)),
                        onTap: _opening == null ? () => _open(entry.key) : null,
                        trailing: _opening == entry.key
                            ? const CircularProgressIndicator.adaptive()
                            : null,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
