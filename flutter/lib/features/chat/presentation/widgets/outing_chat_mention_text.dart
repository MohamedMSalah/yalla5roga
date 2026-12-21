import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/chat_mentions.dart';

export '../providers/chat_mentions.dart' show outingChatMentionAllToken;

class OutingChatMentionText extends StatelessWidget {
  const OutingChatMentionText({
    super.key,
    required this.text,
    required this.members,
    required this.style,
    required this.mentionStyle,
  });

  final String text;
  final List<GroupMember> members;
  final TextStyle style;
  final TextStyle mentionStyle;

  @override
  Widget build(BuildContext context) {
    final names = <String>[
      outingChatMentionAllToken,
      ...members
          .map(MemberDisplayName.resolve)
          .where((name) => name.trim().isNotEmpty),
    ]..sort((a, b) => b.length.compareTo(a.length));

    final stable = RegExp(r'<@([^|<>]+)\|([^<>]*)>');
    if (stable.hasMatch(text)) {
      final byId = {for (final m in members) m.id: m};
      final spans = <InlineSpan>[];
      var end = 0;
      for (final match in stable.allMatches(text)) {
        if (match.start > end) {
          _appendPlainSegment(
            spans,
            text.substring(end, match.start),
            const [outingChatMentionAllToken],
          );
        }
        String name;
        try {
          final id = Uri.decodeComponent(match[1]!);
          final member = byId[id];
          name = member != null
              ? MemberDisplayName.resolve(member)
              : Uri.decodeComponent(match[2]!);
        } on FormatException {
          name = match[2]!;
        }
        spans.add(TextSpan(text: '@$name', style: mentionStyle));
        end = match.end;
      }
      if (end < text.length) {
        _appendPlainSegment(
          spans,
          text.substring(end),
          const [outingChatMentionAllToken],
        );
      }
      return Text.rich(TextSpan(children: spans));
    }
    if (!text.contains('@')) {
      return Text(text, style: style);
    }

    final spans = <InlineSpan>[];
    _appendPlainSegment(spans, text, names);
    return Text.rich(TextSpan(children: spans));
  }

  void _appendPlainSegment(
    List<InlineSpan> spans,
    String segment,
    List<String> names,
  ) {
    if (!segment.contains('@')) {
      spans.add(TextSpan(text: segment, style: style));
      return;
    }
    var i = 0;
    while (i < segment.length) {
      if (segment[i] != '@') {
        final nextAt = segment.indexOf('@', i);
        final end = nextAt < 0 ? segment.length : nextAt;
        spans.add(TextSpan(text: segment.substring(i, end), style: style));
        i = end;
        continue;
      }

      var matched = false;
      for (final name in names) {
        final token = '@$name';
        if (segment.startsWith(token, i)) {
          final boundary = i + token.length;
          final okBoundary =
              boundary >= segment.length ||
              RegExp(r'[\s,.!?;:]').hasMatch(segment[boundary]);
          if (okBoundary) {
            spans.add(TextSpan(text: token, style: mentionStyle));
            i = boundary;
            matched = true;
            break;
          }
        }
      }
      if (!matched) {
        spans.add(TextSpan(text: '@', style: style));
        i += 1;
      }
    }
  }
}
