import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_invitation_record.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';

class Group {
  static const maxBioLength = 160;

  const Group({
    required this.id,
    required this.name,
    required this.outings,
    required this.image,
    required this.members,
    this.pendingMembers = const [],
    this.invitationHistory = const [],
    this.bio = '',
    this.createdAt,
    this.listedMemberCount,
    this.cachedAcceptedMemberIds = const [],
    this.previewAvatars = const [],
    this.cuserRole = GroupRole.member,
    this.activity,
    this.appDownloadUrl,
  });

  final String id;
  final String name;
  final int outings;
  final String image;

  /// Canonical membership list. Count and avatars are derived from this when loaded.
  final List<GroupMember> members;
  final List<GroupMember> pendingMembers;
  final List<GroupInvitationRecord> invitationHistory;

  /// Optional group description / bio from the API.
  final String bio;
  final DateTime? createdAt;

  /// `member_count` from list/create payloads when the full members list is not loaded yet.
  final int? listedMemberCount;

  // The Groups summary can use matching offline roster IDs without publishing
  // cached member profiles or roles to group management.
  final List<String> cachedAcceptedMemberIds;

  /// Image references from the list projection without membership details.
  final List<String> previewAvatars;

  final GroupRole cuserRole;
  final GroupActivity? activity;
  final String? appDownloadUrl;

  String get coverUrl => image;

  int get memberCount {
    if (members.isNotEmpty) return members.length;
    return listedMemberCount ?? 0;
  }

  int get outingCount => outings;

  List<GroupMember> get acceptedRoster => {
    for (final member in members)
      if (!member.isPending &&
          member.id.isNotEmpty &&
          !member.id.startsWith('preview_'))
        member.id: member,
  }.values.toList(growable: false);

  int? get acceptedMemberCount {
    if (listedMemberCount case final count?) return count;
    final accepted = members
        .where(
          (member) =>
              !member.isPending &&
              member.id.isNotEmpty &&
              !member.id.startsWith('preview_'),
        )
        .length;
    return accepted > 0 ? accepted : null;
  }

  List<String> get avatars => members.isEmpty
      ? previewAvatars
      : [
          for (final member in members)
            if (!member.isPending && member.avatar.isNotEmpty) member.avatar,
        ];

  bool get isOwner => cuserRole == GroupRole.owner;

  GroupMember? get owner {
    for (final member in members) {
      if (member.role == GroupRole.owner) return member;
    }
    return null;
  }

  GroupMember? memberById(String id) {
    for (final member in members) {
      if (member.id == id) return member;
    }
    return null;
  }

  bool containsMember({String? id, String? phone}) {
    for (final member in members) {
      if (id != null && (member.id == id || member.name == id)) return true;
      if (phone != null &&
          phone.isNotEmpty &&
          (member.phone == phone ||
              member.id == phone ||
              member.name == phone)) {
        return true;
      }
    }
    return false;
  }

  Group copyWith({
    String? id,
    String? name,
    int? outings,
    String? image,
    List<GroupMember>? members,
    List<GroupMember>? pendingMembers,
    List<GroupInvitationRecord>? invitationHistory,
    String? bio,
    int? listedMemberCount,
    List<String>? cachedAcceptedMemberIds,
    String? lastMessage,
    int? unread,
    bool? featured,
    String? decision,
    GroupRole? cuserRole,
    GroupActivity? activity,
    String? appDownloadUrl,
  }) {
    return Group(
      id: id ?? this.id,
      name: name ?? this.name,
      outings: outings ?? this.outings,
      image: image ?? this.image,
      members: members ?? this.members,
      pendingMembers: pendingMembers ?? this.pendingMembers,
      invitationHistory: invitationHistory ?? this.invitationHistory,
      bio: bio ?? this.bio,
      createdAt: createdAt,
      listedMemberCount: listedMemberCount ?? this.listedMemberCount,
      cachedAcceptedMemberIds:
          cachedAcceptedMemberIds ?? this.cachedAcceptedMemberIds,
      previewAvatars: previewAvatars,
      cuserRole: cuserRole ?? this.cuserRole,
      activity: activity ?? this.activity,
      appDownloadUrl: appDownloadUrl ?? this.appDownloadUrl,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'outings': outings,
    'image': image,
    'bio': bio,
    if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
    'cuserRole': cuserRole.name,
    'member_count': memberCount,
    'members': memberCount,
    'people': [for (final member in members) member.toJson()],
    'pendingMembers': [for (final member in pendingMembers) member.toJson()],
    'invitation_history': [for (final item in invitationHistory) item.toJson()],
    'avatars': avatars,
  };

  factory Group.fromJson(Map<String, dynamic> json) {
    final peopleRaw = json['people'] ?? json['membersList'];
    final membersField = json['members'];
    final membersRaw =
        peopleRaw ?? (membersField is List ? membersField : null);
    final parsedMembers = <GroupMember>[
      if (membersRaw is List)
        for (final item in membersRaw)
          if (item is Map)
            GroupMember.fromJson(Map<String, dynamic>.from(item)),
    ];

    final avatarUrls = <String>{
      for (final item in json['avatars'] as List? ?? const [])
        if (item is String && item.isNotEmpty) item,
      // Older snapshots serialized preview-only images as synthetic members.
      for (final member in parsedMembers)
        if (member.id.startsWith('preview_') && member.avatar.isNotEmpty)
          member.avatar,
    }.take(2).toList(growable: false);

    final members = parsedMembers
        .where((member) => !member.id.startsWith('preview_'))
        .toList(growable: false);

    final listedMemberCount =
        _readOptionalInt(json['member_count']) ??
        (membersField is num || membersField is String
            ? _readOptionalInt(membersField)
            : null);

    return Group(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      outings: _readInt(json['outings']),
      bio: json['bio'] as String? ?? json['description'] as String? ?? '',
      image: json['image'] as String? ?? json['coverUrl'] as String? ?? '',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      members: members,
      previewAvatars: avatarUrls,
      pendingMembers: [
        for (final item in json['pendingMembers'] as List? ?? const [])
          if (item is Map)
            GroupMember.fromJson(Map<String, dynamic>.from(item)),
      ],
      listedMemberCount: listedMemberCount,
      invitationHistory: [
        for (final item in json['invitation_history'] as List? ?? const [])
          if (item is Map)
            GroupInvitationRecord.fromJson(Map<String, dynamic>.from(item)),
      ],
      activity: json.containsKey("activity_items")
          ? GroupActivity.fromJson(json)
          : null,
      cuserRole: GroupRole.fromApi(
        json['cuserRole'] as String? ??
            json['myRole'] as String? ??
            json['my_role'] as String?,
      ),
    );
  }

  static int _readInt(Object? value) {
    return _readOptionalInt(value) ?? 0;
  }

  static int? _readOptionalInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}
