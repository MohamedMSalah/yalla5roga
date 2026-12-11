import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

/// Token inserted by the chat composer for @all.
const outingChatMentionAllToken = 'all';

typedef ChatMentionSpan = ({int start, int end, String id, String name});

List<ChatMentionSpan> retainChatMentions(
  String previous,
  String next,
  Iterable<ChatMentionSpan> mentions,
) {
  var prefix = 0;
  while (prefix < next.length &&
      prefix < previous.length &&
      next[prefix] == previous[prefix]) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < next.length - prefix &&
      suffix < previous.length - prefix &&
      next[next.length - suffix - 1] ==
          previous[previous.length - suffix - 1]) {
    suffix++;
  }
  final oldEnd = previous.length - suffix;
  final delta = next.length - previous.length;
  final retained = <ChatMentionSpan>[];
  for (final mention in mentions) {
    if (mention.end <= prefix) {
      retained.add(mention);
    } else if (mention.start >= oldEnd) {
      retained.add((
        start: mention.start + delta,
        end: mention.end + delta,
        id: mention.id,
        name: mention.name,
      ));
    }
  }
  return retained;
}

({int start, String query})? chatMentionAt(String text, int cursor) {
  if (cursor < 0 || cursor > text.length) return null;
  final before = text.substring(0, cursor);
  final start = before.lastIndexOf('@');
  if (start < 0) return null;
  if (start > 0) {
    final previous = before[start - 1];
    if (previous != ' ' && previous != '\n' && previous != '\t') return null;
  }
  final query = before.substring(start + 1);
  if (query.contains('\n') || query.length > 80) return null;
  return (start: start, query: query);
}

bool showChatMentionAll(String? query) {
  if (query == null) return false;
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return outingChatMentionAllToken.startsWith(q) ||
      'everyone'.startsWith(q) ||
      'الجميع'.startsWith(q);
}

List<GroupMember> chatMentionCandidates(
  List<GroupMember> members, {
  required String? query,
  String? currentUserId,
}) {
  if (query == null) return const [];
  final q = query.trim().toLowerCase();
  final filtered = members.where((member) {
    if (currentUserId != null &&
        currentUserId.isNotEmpty &&
        member.id == currentUserId) {
      return false;
    }
    final name = MemberDisplayName.resolve(member).toLowerCase();
    if (name.isEmpty) return false;
    if (q.isEmpty) return true;
    return name.contains(q) ||
        name.split(RegExp(r'\s+')).any((part) => part.startsWith(q));
  }).toList();
  filtered.sort(
    (a, b) =>
        MemberDisplayName.resolve(a).compareTo(MemberDisplayName.resolve(b)),
  );
  return filtered;
}

String encodeChatMentions(String text, Iterable<ChatMentionSpan> spans) {
  final mentions = [...spans]..sort((a, b) => b.start.compareTo(a.start));
  for (final mention in mentions) {
    if (text.substring(mention.start, mention.end) == '@${mention.name}' &&
        (mention.end == text.length ||
            RegExp(r'[\s,.!?;:]').hasMatch(text[mention.end]))) {
      text = text.replaceRange(
        mention.start,
        mention.end,
        '<@${Uri.encodeComponent(mention.id)}|${Uri.encodeComponent(mention.name)}>',
      );
    }
  }
  return text.trim();
}
