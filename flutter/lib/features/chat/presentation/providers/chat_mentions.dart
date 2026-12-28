import 'dart:math' as math;

import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

/// Token inserted by the chat composer for @all.
const outingChatMentionAllToken = 'all';

typedef ChatMentionSpan = ({int start, int end, String id, String name});

final _wordCharPattern = RegExp(r'[\p{L}\p{N}_]', unicode: true);
final _endBoundaryPattern = RegExp(r'[\s,.!?;:]');
final _canonicalMentionPattern = RegExp(r'<@([^|<>]+)\|([^<>]*)>');

bool _isValidMentionSpan(String text, ChatMentionSpan span) {
  if (span.start < 0 || span.end > text.length || span.start >= span.end) {
    return false;
  }
  if (text.substring(span.start, span.end) != '@${span.name}') {
    return false;
  }
  if (span.start > 0 && _wordCharPattern.hasMatch(text[span.start - 1])) {
    return false;
  }
  if (span.end < text.length && !_endBoundaryPattern.hasMatch(text[span.end])) {
    return false;
  }
  return true;
}

List<ChatMentionSpan> retainChatMentions(
  String previous,
  String next,
  Iterable<ChatMentionSpan> mentions, {
  int? previousCursor,
  int? nextCursor,
}) {
  if (previous == next) return List.of(mentions);
  var maxPrefix = math.min(previous.length, next.length);
  if (previousCursor != null && previousCursor >= 0) {
    maxPrefix = math.min(maxPrefix, previousCursor);
  }
  if (nextCursor != null && nextCursor >= 0) {
    maxPrefix = math.min(maxPrefix, nextCursor);
  }
  var prefix = 0;
  while (prefix < maxPrefix && next[prefix] == previous[prefix]) {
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
    ChatMentionSpan? candidate;
    if (mention.end <= prefix) {
      candidate = mention;
    } else if (mention.start >= oldEnd) {
      candidate = (
        start: mention.start + delta,
        end: mention.end + delta,
        id: mention.id,
        name: mention.name,
      );
    }
    if (candidate != null && _isValidMentionSpan(next, candidate)) {
      retained.add(candidate);
    }
  }
  return retained;
}

({String text, int cursor, List<ChatMentionSpan> mentions}) insertChatMention({
  required String text,
  required int replaceStart,
  required int replaceEnd,
  required String memberId,
  required String displayName,
  required Iterable<ChatMentionSpan> existingMentions,
}) {
  final start = replaceStart.clamp(0, text.length);
  final end = replaceEnd.clamp(start, text.length);
  final needsLeadingSpace =
      start > 0 && !RegExp(r'\s').hasMatch(text[start - 1]);
  final needsTrailingSpace =
      end >= text.length || !RegExp(r'\s').hasMatch(text[end]);
  final prefix = needsLeadingSpace ? ' ' : '';
  final token = '@$displayName';
  final suffix = needsTrailingSpace ? ' ' : '';
  final replacement = '$prefix$token$suffix';
  final nextText = text.replaceRange(start, end, replacement);
  final mentionStart = start + prefix.length;
  final mentionEnd = mentionStart + token.length;
  final cursor = (mentionEnd + 1).clamp(0, nextText.length);
  final delta = replacement.length - (end - start);

  final updated = <ChatMentionSpan>[];
  for (final span in existingMentions) {
    if (span.end <= start) {
      if (_isValidMentionSpan(nextText, span)) updated.add(span);
    } else if (span.start >= end) {
      final shifted = (
        start: span.start + delta,
        end: span.end + delta,
        id: span.id,
        name: span.name,
      );
      if (_isValidMentionSpan(nextText, shifted)) updated.add(shifted);
    }
  }
  updated.add((
    start: mentionStart,
    end: mentionEnd,
    id: memberId,
    name: displayName,
  ));
  updated.sort((a, b) => a.start.compareTo(b.start));
  return (text: nextText, cursor: cursor, mentions: updated);
}

({String text, List<ChatMentionSpan> mentions}) decodeChatMessageMentions(
  String rawText,
  List<GroupMember> members,
) {
  final matches = _canonicalMentionPattern.allMatches(rawText).toList();
  if (matches.isEmpty) {
    return (text: rawText, mentions: const []);
  }
  final byId = {for (final member in members) member.id: member};
  var text = rawText;
  for (final match in matches.reversed) {
    String id;
    String fallbackName;
    try {
      id = Uri.decodeComponent(match[1]!);
      fallbackName = Uri.decodeComponent(match[2]!);
    } on FormatException {
      id = match[1]!;
      fallbackName = match[2]!;
    }
    final member = byId[id];
    final name = member != null
        ? MemberDisplayName.resolve(member)
        : fallbackName;
    text = text.replaceRange(match.start, match.end, '@$name');
  }
  final spans = <ChatMentionSpan>[];
  var offset = 0;
  for (final match in matches) {
    String id;
    String fallbackName;
    try {
      id = Uri.decodeComponent(match[1]!);
      fallbackName = Uri.decodeComponent(match[2]!);
    } on FormatException {
      id = match[1]!;
      fallbackName = match[2]!;
    }
    final member = byId[id];
    final name = member != null
        ? MemberDisplayName.resolve(member)
        : fallbackName;
    final start = match.start + offset;
    spans.add((start: start, end: start + name.length + 1, id: id, name: name));
    offset += name.length + 1 - (match.end - match.start);
  }
  return (text: text, mentions: spans);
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
    if (member.isPending || member.id.isEmpty) return false;
    if (currentUserId != null &&
        currentUserId.isNotEmpty &&
        member.id == currentUserId) {
      return false;
    }
    final resolved = MemberDisplayName.resolve(member).toLowerCase();
    final raw = member.name.trim().toLowerCase();
    if (resolved.isEmpty && raw.isEmpty) return false;
    if (q.isEmpty) return true;
    return resolved.contains(q) ||
        resolved.split(RegExp(r'\s+')).any((part) => part.startsWith(q)) ||
        (raw.isNotEmpty &&
            (raw.contains(q) ||
                raw.split(RegExp(r'\s+')).any((part) => part.startsWith(q))));
  }).toList();
  filtered.sort((a, b) {
    final cmp = MemberDisplayName.resolve(a)
        .toLowerCase()
        .compareTo(MemberDisplayName.resolve(b).toLowerCase());
    return cmp != 0 ? cmp : a.id.compareTo(b.id);
  });
  return filtered;
}

String encodeChatMentions(String text, Iterable<ChatMentionSpan> spans) {
  final mentions = [...spans]..sort((a, b) => b.start.compareTo(a.start));
  for (final mention in mentions) {
    if (_isValidMentionSpan(text, mention)) {
      text = text.replaceRange(
        mention.start,
        mention.end,
        '<@${Uri.encodeComponent(mention.id)}|${Uri.encodeComponent(mention.name)}>',
      );
    }
  }
  return text.trim();
}
