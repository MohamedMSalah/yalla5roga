import 'package:yalla_5roga/features/groups/domain/entities/group.dart';

class UnregisteredGroupInvitee {
  const UnregisteredGroupInvitee({
    required this.phone,
    this.displayName,
    this.invitationId,
    this.whatsappUrl,
  });

  final String phone;
  final String? displayName;
  final String? invitationId;
  final String? whatsappUrl;
}

class CreateGroupResult {
  const CreateGroupResult({
    required this.group,
    required this.replayed,
    required this.totalInvites,
    required this.registeredCount,
    required this.unregisteredCount,
    required this.appDownloadUrl,
    required this.unregisteredItems,
  });

  final Group group;
  final bool replayed;
  final int totalInvites;
  final int registeredCount;
  final int unregisteredCount;
  final String appDownloadUrl;
  final List<UnregisteredGroupInvitee> unregisteredItems;
}
