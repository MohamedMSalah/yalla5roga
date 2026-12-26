import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';

class GroupMember {
  const GroupMember({
    required this.id,
    required this.name,
    required this.avatar,
    this.role = GroupRole.member,
    this.phone,
    this.isPending = false,
    this.outingInvitationStatus,
    this.isRegistered,
    this.phoneMasked,
    this.invitedByUserId,
  });

  final String id;
  final String name;
  final String avatar;
  final GroupRole role;
  final bool isPending;

  /// Explicit outing guest projection. Ordinary group members have no invitation state.
  final String? outingInvitationStatus;

  /// Egyptian phone in `+20…` form when known (for contact name matching).
  final String? phone;

  /// For pending group invitations: whether the invitee already has an active account.
  final bool? isRegistered;

  /// Masked phone shown to non-owner/non-inviter group members to protect privacy.
  final String? phoneMasked;

  /// User ID of the inviter for pending group invitations.
  final String? invitedByUserId;

  String get avatarUrl => avatar;

  GroupMember copyWith({
    String? id,
    String? name,
    String? avatar,
    GroupRole? role,
    String? phone,
    bool? isRegistered,
    String? phoneMasked,
    String? invitedByUserId,
  }) {
    return GroupMember(
      id: id ?? this.id,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      role: role ?? this.role,
      phone: phone ?? this.phone,
      isPending: isPending,
      outingInvitationStatus: outingInvitationStatus,
      isRegistered: isRegistered ?? this.isRegistered,
      phoneMasked: phoneMasked ?? this.phoneMasked,
      invitedByUserId: invitedByUserId ?? this.invitedByUserId,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'avatar': avatar,
    'role': role.name,
    'phone': phone,
    if (isPending) 'is_pending': true,
    if (isRegistered != null) 'is_registered': isRegistered,
    if (phoneMasked != null) 'phone_masked': phoneMasked,
    if (invitedByUserId != null) 'invited_by_user_id': invitedByUserId,
  };

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    return GroupMember(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      avatar: json['avatar'] as String? ?? '',
      role: GroupRole.fromApi(json['role'] as String?),
      phone: json['phone'] as String?,
      isPending: json['is_pending'] == true,
      isRegistered: json['is_registered'] as bool?,
      phoneMasked: json['phone_masked'] as String?,
      invitedByUserId: json['invited_by_user_id'] as String?,
    );
  }
}
