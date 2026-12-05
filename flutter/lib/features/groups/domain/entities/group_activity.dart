enum GroupActivityKind { chat, outing, voting }

typedef GroupActivityCounts = ({int chat, int outings, int voting});

class GroupActivity {
  const GroupActivity(this.items);
  final List<GroupActivityItem> items;

  factory GroupActivity.fromJson(Map<String, dynamic> json) => GroupActivity([
    for (final item in json['activity_items'] as List? ?? const [])
      if (item is Map<String, dynamic>) GroupActivityItem.fromJson(item),
  ]);
}

class GroupActivityItem {
  const GroupActivityItem({
    required this.outingId,
    required this.title,
    required this.messages,
    this.latestMessageId,
    required this.unseenOuting,
    this.outingExpiresAt,
    this.votingRound,
    this.votingExpiresAt,
  });

  final String outingId;
  final String title;
  final int messages;
  final String? latestMessageId;
  final bool unseenOuting;
  final DateTime? outingExpiresAt;
  final int? votingRound;
  final DateTime? votingExpiresAt;

  factory GroupActivityItem.fromJson(Map<String, dynamic> json) =>
      GroupActivityItem(
        outingId: json['outing_id'] as String,
        title: json['outing_title'] as String? ?? '',
        messages: (json['unread_messages_count'] as int? ?? 0).clamp(
          0,
          2147483647,
        ),
        latestMessageId: json['latest_unread_message_id'] as String?,
        unseenOuting: json['unseen_outing'] == true,
        outingExpiresAt: _date(json['outing_expires_at']),
        votingRound: json['unseen_voting_round'] as int?,
        votingExpiresAt: _date(json['voting_expires_at']),
      );

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;
}

class GroupActivityView {
  const GroupActivityView({
    required this.kind,
    required this.outingId,
    required this.groupId,
    this.round,
    this.messageId,
    this.sentAt,
  });

  final GroupActivityKind kind;
  final String outingId;
  final String? groupId;
  final int? round;
  final String? messageId;
  final DateTime? sentAt;

  String get key => '${kind.name}:$outingId:${round ?? 0}';

  bool supersedes(GroupActivityView other) {
    if (kind != GroupActivityKind.chat) return false;
    final order = sentAt!.compareTo(other.sentAt!);
    return order > 0 ||
        order == 0 && messageId!.compareTo(other.messageId!) > 0;
  }

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'outing': outingId,
    'group': groupId,
    'round': round,
    'message': messageId,
    'sent_at': sentAt?.toIso8601String(),
  };

  factory GroupActivityView.fromJson(Map<String, dynamic> json) =>
      GroupActivityView(
        kind: GroupActivityKind.values.byName(json['kind'] as String),
        outingId: json['outing'] as String,
        groupId: json['group'] as String?,
        round: json['round'] as int?,
        messageId: json['message'] as String?,
        sentAt: GroupActivityItem._date(json['sent_at']),
      );
}
