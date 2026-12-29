import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/features/chat/presentation/pages/outing_chat_page.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/group_activity_page.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/cards/group_card.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/groups_skeleton.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/groups_style.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';

typedef _ListState = ({
  List<String> ids,
  bool searching,
  bool loading,
  String? error,
});

class GroupsList extends StatelessWidget {
  const GroupsList({super.key, required this.onOpenGroup});

  final ValueChanged<String> onOpenGroup;

  @override
  Widget build(BuildContext context) =>
      Selector2<GroupsProvider, OutingsProvider, _ListState>(
        selector: (_, groups, outings) => (
          ids: groups.visibleGroupIds(
            groups.filter == GroupsFilter.mostActive
                ? outings.groupOutingCounts
                : null,
          ),
          searching: groups.query.trim().isNotEmpty,
          loading: groups.isInitialLoading && groups.groups.isEmpty,
          error: groups.groups.isEmpty ? groups.errorMessage : null,
        ),
        shouldRebuild: (before, after) =>
            before.loading != after.loading ||
            before.error != after.error ||
            before.searching != after.searching ||
            !listEquals(before.ids, after.ids),
        builder: (context, state, _) {
          final provider = context.read<GroupsProvider>();
          if (state.loading) return const GroupsSkeleton();
          if (state.error case final message?) {
            return SliverToBoxAdapter(
              child: AppErrorState(
                message: message,
                onRetry: () => provider.refresh(forceRefresh: true),
              ),
            );
          }
          if (state.ids.isEmpty) {
            return SliverToBoxAdapter(
              child: _EmptyGroups(
                searching: state.searching,
                onClear: () => provider.setQuery(''),
              ),
            );
          }
          final indexById = {
            for (final (index, id) in state.ids.indexed) id: index,
          };
          return Selector2<
            NotificationsProvider?,
            OutingsProvider,
            Map<String, GroupCardMessage>
          >(
            selector: (_, inbox, outings) => selectUnreadActiveOutingMessages(
              inbox?.items ?? const [],
              findOuting: outings.findById,
            ),
            builder: (context, messages, _) => SliverList.builder(
              itemCount: state.ids.length,
              findChildIndexCallback: (key) =>
                  key is ValueKey<String> ? indexById[key.value] : null,
              itemBuilder: (context, index) {
                final id = state.ids[index];
                return Padding(
                  key: ValueKey(id),
                  padding: EdgeInsets.only(
                    top: index == 0 ? 0 : GroupsStyle.gap,
                  ),
                  child: _GroupListItem(
                    id: id,
                    message: messages[id],
                    onOpenGroup: onOpenGroup,
                  ),
                );
              },
            ),
          );
        },
      );
}

/// Active outing eligible to surface unread chat messages on a [GroupCard].
bool isActiveGroupOuting(Outing outing, {DateTime? now}) {
  final clock = now ?? DateTime.now();
  if (outing.status != OutingStatus.draft &&
      outing.status != OutingStatus.voting &&
      outing.status != OutingStatus.confirmed) {
    return false;
  }
  if (outing.isChatClosed) return false;
  if (outing.endsAt != null && !outing.endsAt!.isAfter(clock)) return false;
  return true;
}

/// Selects the newest **unread** chat message belonging to an **active**
/// outing chat for each group.
Map<String, GroupCardMessage> selectUnreadActiveOutingMessages(
  List<NotificationItem> items, {
  required Outing? Function(String outingId) findOuting,
  DateTime? now,
}) {
  final latest = <String, GroupCardMessage>{};
  for (final item in items) {
    if (!item.unread) continue;
    final groupId = item.groupId;
    final outingId = item.outingId;
    if (groupId == null ||
        outingId == null ||
        (item.eventType != 'chat_message' &&
            item.type != 'chat_message' &&
            item.type != 'chat')) {
      continue;
    }
    final outing = findOuting(outingId);
    if (outing == null ||
        outing.groupId != groupId ||
        !isActiveGroupOuting(outing, now: now)) {
      continue;
    }
    final deleted = item.payload['deleted'];
    final body = item.body.trim();
    if (body.isEmpty || deleted == true || deleted == 'true') continue;

    final sentAt = item.payload['messageSentAt'];
    final time =
        (sentAt is String ? DateTime.tryParse(sentAt) : null) ?? item.createdAt;
    final previous = latest[groupId];
    if (previous != null &&
        (time == null || previous.time?.isBefore(time) == false)) {
      continue;
    }
    final sender = item.payload['senderName'];
    latest[groupId] = (
      sender: sender is String ? sender.trim() : '',
      body: body,
      time: time,
    );
  }
  return latest;
}

typedef _CardData = ({
  String name,
  String bio,
  String image,
  int? members,
  int? outings,
  bool isOwner,
  List<String> memberAvatars,
  GroupActivityCounts activity,
});

class _GroupListItem extends StatelessWidget {
  const _GroupListItem({
    required this.id,
    required this.message,
    required this.onOpenGroup,
  });

  final String id;
  final GroupCardMessage? message;
  final ValueChanged<String> onOpenGroup;

  @override
  Widget build(BuildContext context) =>
      Selector2<GroupsProvider, OutingsProvider, _CardData?>(
        selector: (_, groups, outings) {
          final group = groups.listedGroup(id);
          if (group == null) return null;
          final counts = outings.groupOutingCounts;
          final rawActivity = groups.activityFor(id);
          final items = groups.activityItems(id);
          var activeChatUnread = 0;
          if (items.isNotEmpty) {
            for (final item in items) {
              if (item.messages <= 0) continue;
              final outing = outings.findById(item.outingId);
              if (outing != null &&
                  outing.groupId == id &&
                  isActiveGroupOuting(outing)) {
                activeChatUnread += item.messages;
              }
            }
          } else {
            activeChatUnread = rawActivity.chat;
          }
          final effectiveActivity = (
            chat: activeChatUnread,
            outings: rawActivity.outings,
            voting: rawActivity.voting,
          );
          return (
            name: group.name,
            bio: group.bio,
            image: group.image,
            members: group.acceptedMemberCount,
            outings: counts == null ? null : counts[id] ?? 0,
            isOwner: group.cuserRole == GroupRole.owner,
            memberAvatars: group.avatars.take(4).toList(growable: false),
            activity: effectiveActivity,
          );
        },
        builder: (context, data, _) => data == null
            ? const SizedBox.shrink()
            : GroupCard(
                groupId: id,
                name: data.name,
                bio: data.bio,
                image: data.image,
                members: data.members,
                outings: data.outings,
                isOwner: data.isOwner,
                memberAvatars: data.memberAvatars,
                message: data.activity.chat > 0 ? message : null,
                onTap: () => onOpenGroup(id),
                activity: data.activity,
                onActivity: (kind) {
                  if (kind == GroupActivityKind.chat) {
                    final outages = context.read<OutingsProvider>();
                    final threads = context
                        .read<GroupsProvider>()
                        .activityItems(id)
                        .where((item) {
                          if (item.messages <= 0) return false;
                          final outing = outages.findById(item.outingId);
                          return outing != null &&
                              outing.groupId == id &&
                              isActiveGroupOuting(outing);
                        })
                        .take(2)
                        .toList();
                    if (threads.length == 1) {
                      final outing = outages.findById(threads.single.outingId);
                      if (outing != null && outing.groupId == id) {
                        Get.to(() => OutingChatPage(event: outing));
                        return;
                      }
                    }
                  }
                  Get.to(
                    () => GroupActivityPage(
                      groupId: id,
                      groupName: data.name,
                      kind: kind,
                    ),
                  );
                },
              ),
      );
}

class _EmptyGroups extends StatelessWidget {
  const _EmptyGroups({required this.searching, required this.onClear});

  final bool searching;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppEmptyState(
          icon: searching ? Icons.search_off_rounded : Icons.groups_outlined,
          message: searching ? l10n.noGroupsFound : l10n.noGroups,
          subtitle: searching ? null : l10n.noGroupsHint,
          compact: true,
        ),
        if (searching)
          TextButton(onPressed: onClear, child: Text(l10n.clearGroupSearch)),
      ],
    );
  }
}
