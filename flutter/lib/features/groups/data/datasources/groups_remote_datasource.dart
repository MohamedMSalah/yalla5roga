import 'package:dio/dio.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_remote_datasource.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_invitation_record.dart';
import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/core/utils/remote_image_url.dart';
import 'package:yalla_5roga/features/groups/domain/entities/create_group_result.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_invitee_lookup.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_invite_result.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';

abstract class GroupsDataSource {
  Future<void> deleteGroup(String id);
  Future<List<Group>> getGroups();
  Future<Group> getGroup(String groupId);
  Future<Group> createGroup(Group group);
  Future<GroupInviteeLookupSummary> lookupInvitees(List<String> phones);
  Future<CreateGroupResult> createGroupWithInvitations(
    Group group, {
    required String createRequestKey,
    required List<String> inviteePhones,
  });
  Future<Group> updateGroup(
    String groupId, {
    String? name,
    String? bio,
    String? image,
  });
  Future<Group> addMember(String groupId, GroupMember member);
  Future<Group> removeMember(
    String groupId,
    String memberId, {
    bool pending = false,
  });
  Future<void> leaveGroup(String groupId, String userId);
  Future<GroupInviteResult> inviteByPhone({
    required String groupId,
    required String phoneNumber,
    bool whatsappOptIn = false,
  });
  GroupMember? memberById(String id);
  GroupMember? memberByPhone(String phone);
  String groupsForMember(String id);
  List<GroupMember> get contacts;
}

/// Live Dio datasource aligned with `/api/groups` OpenAPI contract.
class GroupsRemoteDataSource implements GroupsDataSource {
  GroupsRemoteDataSource(this._client, {OutingChatRemoteDataSourceImpl? chat})
    : _chat = chat ?? OutingChatRemoteDataSourceImpl(_client);

  final ApiClient _client;
  final OutingChatRemoteDataSourceImpl _chat;

  @override
  Future<void> deleteGroup(String id) =>
      _removeGroupAccess(id, ApiConstants.group(id));

  Future<void> _removeGroupAccess(String groupId, String path) async {
    final store = _client.snapshots;
    final uid = store?.userId();
    final generation = store?.generation;
    final key = store?.keyFor(ApiConstants.group(groupId), null);
    await _client.delete(path);
    if (store != null &&
        key != null &&
        store.userId() == uid &&
        store.generation == generation) {
      await store.mergeCollectionItem(ApiConstants.groupsCuser, {
        'id': groupId,
      }, remove: true);
      try {
        await store.removeResource(key);
      } catch (_) {
        // The server has already confirmed the change. Reconcile the live list.
      }
    }
  }

  @override
  List<GroupMember> get contacts => const [];

  @override
  Future<List<Group>> getGroups() async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.groupsCuser,
      );
      final items = apiObjectList(
        response.data,
        aliases: const ['groups', 'items'],
      );
      return [
        for (final item in items) _withCachedRoster(_groupFromJson(item)),
      ];
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  Future<Map<String, GroupActivity>> getActivity(Set<String> ids) async {
    final store = _client.snapshots;
    final generation = store?.generation;
    final uid = store?.userId();
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.groupsCuser,
        queryParameters: {'ids': ids.join(',')},
      );
      final rows = apiObjectList(response.data);
      if (store != null &&
          generation == store.generation &&
          uid == store.userId()) {
        await store.mergeGroupActivity(
          ApiConstants.groupsCuser,
          {for (final row in rows) row['id'] as String: row},
          ids,
          generation!,
        );
      }
      return {
        for (final row in rows)
          row['id'] as String: GroupActivity.fromJson(row),
      };
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  Future<void> recordActivity(GroupActivityView view, String uid) async {
    if (view.kind == GroupActivityKind.chat) {
      final messageId = view.messageId;
      if (messageId == null) return;
      await _chat.markRead(
        view.outingId,
        throughMessageId: messageId,
        expectedUid: uid,
      );
      return;
    }
    try {
      await _client.patch<Map<String, dynamic>>(
        ApiConstants.outingActivityView(view.outingId),
        data: {'round_number': ?view.round},
        options: Options(extra: {expectedUserIdKey: uid}),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  Group _withCachedRoster(Group group) {
    final store = _client.snapshots;
    final uid = store?.userId();
    final count = group.listedMemberCount;
    if (store == null || uid == null || count == null || count < 1) {
      return group;
    }
    final key = store.keyFor(ApiConstants.groupMembers(group.id), null);
    final cached = store.read<Map<String, dynamic>>(key);
    if (cached == null) return group;
    final rows = apiObjectList(cached, aliases: const ['items', 'members']);
    if (rows.length != count) return group;
    final ids = {
      for (final row in rows) ?apiString(row['user_id'] ?? row['id']),
    };
    if (ids.length != count || !ids.contains(uid)) {
      return group;
    }
    return group.copyWith(cachedAcceptedMemberIds: List.unmodifiable(ids));
  }

  @override
  Future<Group> getGroup(String groupId) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.group(groupId),
      );
      final group = _groupFromJson(apiPayload(response.data));
      final roster = await _fetchMembers(groupId);
      return group.copyWith(
        invitationHistory: roster.invitationHistory,
        members: roster.members,
        pendingMembers: roster.pendingMembers,
        appDownloadUrl: roster.appDownloadUrl,
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<Group> createGroup(Group group) async {
    try {
      final imageUrl = remoteImageUrlOrNull(group.image);
      final response = await _client.post<Map<String, dynamic>>(
        ApiConstants.groups,
        data: {
          'name': group.name,
          if (group.bio.isNotEmpty) 'bio': group.bio,
          'image_url': ?imageUrl,
        },
      );
      final created = _groupFromJson(apiPayload(response.data));
      // Reload members so the creator/owner card is present immediately.
      final withMembers = await getGroup(created.id);
      return withMembers.copyWith(
        cuserRole: GroupRole.owner,
        listedMemberCount: withMembers.memberCount > 0
            ? withMembers.memberCount
            : (created.listedMemberCount ?? 1),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<Group> updateGroup(
    String groupId, {
    String? name,
    String? bio,
    String? image,
  }) async {
    try {
      final imageUrl = remoteImageUrlOrNull(image);
      final response = await _client.patch<Map<String, dynamic>>(
        ApiConstants.group(groupId),
        data: {
          'name': ?name,
          'bio': ?bio,
          // Local paths are preview-only until an upload pipeline exists.
          'image_url': ?imageUrl,
        },
      );
      return _groupFromJson(apiPayload(response.data));
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<Group> addMember(String groupId, GroupMember member) async {
    try {
      final phone = member.phone?.trim() ?? '';
      if (phone.isEmpty) {
        throw const ServerException('phoneNumber is required to add a member');
      }
      await _client.post<Map<String, dynamic>>(
        ApiConstants.groupMembers(groupId),
        data: {
          'phoneNumber': phone,
          if (member.role == GroupRole.owner) 'role': 'owner',
        },
      );
      return await getGroup(groupId);
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<Group> removeMember(
    String groupId,
    String memberId, {
    bool pending = false,
  }) async {
    try {
      await _client.delete<Map<String, dynamic>>(
        pending
            ? ApiConstants.pendingGroupMember(groupId, memberId)
            : ApiConstants.groupMember(groupId, memberId),
      );
      return await getGroup(groupId);
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<void> leaveGroup(String groupId, String userId) async {
    try {
      // Phase A: no dedicated leave route — DELETE self as member.
      await _removeGroupAccess(
        groupId,
        ApiConstants.groupMember(groupId, userId),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<GroupInviteResult> inviteByPhone({
    required String groupId,
    required String phoneNumber,
    bool whatsappOptIn = false,
  }) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        ApiConstants.groupInvitations(groupId),
        data: {'phoneNumber': phoneNumber, 'whatsappOptIn': whatsappOptIn},
      );
      return GroupInviteResult.fromJson(apiPayload(response.data));
    } on DioException catch (error) {
      // already_pending / already_member return 409 with invite payload.
      final conflict = _inviteConflict(error);
      if (conflict != null) return conflict;
      throw _unwrap(error);
    }
  }

  GroupInviteResult? _inviteConflict(DioException error) {
    if (error.response?.statusCode != 409) return null;
    final body = error.response?.data;
    if (body is! Map) return null;
    final nested = body['data'];
    if (nested is! Map) return null;
    final payload = Map<String, dynamic>.from(nested);
    final outcome = payload['outcome'] as String?;
    if (outcome != 'already_pending' && outcome != 'already_member') {
      return null;
    }
    return GroupInviteResult.fromJson(payload);
  }

  @override
  GroupMember? memberById(String id) => null;

  @override
  GroupMember? memberByPhone(String phone) => null;

  @override
  String groupsForMember(String id) => '';

  @override
  Future<GroupInviteeLookupSummary> lookupInvitees(List<String> phones) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        ApiConstants.lookupGroupInvitees,
        data: {'phones': phones},
      );
      return GroupInviteeLookupSummary.fromJson(apiPayload(response.data));
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<CreateGroupResult> createGroupWithInvitations(
    Group group, {
    required String createRequestKey,
    required List<String> inviteePhones,
  }) async {
    try {
      final imageUrl = remoteImageUrlOrNull(group.image);
      final response = await _client.post<Map<String, dynamic>>(
        ApiConstants.groups,
        data: {
          'name': group.name,
          if (group.bio.isNotEmpty) 'bio': group.bio,
          'image_url': ?imageUrl,
          'create_request_key': createRequestKey,
          if (inviteePhones.isNotEmpty) 'invitee_phones': inviteePhones,
        },
      );
      final body = response.data ?? const <String, dynamic>{};
      final created = _groupFromJson(apiPayload(body));
      final replayed = body['replayed'] == true;
      final invRaw = body['invitations'] is Map
          ? Map<String, dynamic>.from(body['invitations'] as Map)
          : const <String, dynamic>{};
      final appDownloadUrl = apiString(invRaw['app_download_url']) ?? '';
      final rawItems = invRaw['items'] is List
          ? invRaw['items'] as List
          : const <dynamic>[];
      final unregistered = <UnregisteredGroupInvitee>[];
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        if (item['registered'] == true || item['status'] != 'pending') continue;
        final phone = apiString(item['phone']);
        if (phone == null || phone.isEmpty) continue;
        unregistered.add(
          UnregisteredGroupInvitee(
            phone: phone,
            invitationId: apiString(item['invitation_id']),
            whatsappUrl: apiString(item['whatsapp_url']),
          ),
        );
      }
      final withMembers = await getGroup(created.id);
      final hydrated = withMembers.copyWith(
        cuserRole: GroupRole.owner,
        appDownloadUrl: appDownloadUrl.isNotEmpty
            ? appDownloadUrl
            : withMembers.appDownloadUrl,
        listedMemberCount: withMembers.memberCount > 0
            ? withMembers.memberCount
            : (created.listedMemberCount ?? 1),
      );
      return CreateGroupResult(
        group: hydrated,
        replayed: replayed,
        totalInvites: (invRaw['total'] as num?)?.toInt() ?? 0,
        registeredCount: (invRaw['registered_count'] as num?)?.toInt() ?? 0,
        unregisteredCount:
            (invRaw['unregistered_count'] as num?)?.toInt() ??
            unregistered.length,
        appDownloadUrl: appDownloadUrl,
        unregisteredItems: unregistered,
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  Future<
    ({
      List<GroupMember> members,
      List<GroupMember> pendingMembers,
      List<GroupInvitationRecord> invitationHistory,
      String? appDownloadUrl,
    })
  >
  _fetchMembers(String groupId) async {
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.groupMembers(groupId),
    );
    final items = apiObjectList(
      response.data,
      aliases: const ['items', 'members'],
    );
    return (
      members: [for (final item in items) _memberFromJson(item)],
      invitationHistory: [
        for (final item in apiObjectList(response.data?['invitation_history']))
          GroupInvitationRecord.fromJson(item),
      ],
      pendingMembers: [
        for (final item in apiObjectList(response.data?['pending_members']))
          if (item['invitation_id'] case final String id)
            GroupMember(
              id: id,
              name: apiString(item['invitee_name']) ?? '',
              avatar: '',
              phone: apiString(item['phone']),
              phoneMasked: apiString(item['phone_masked']),
              isRegistered: item['is_registered'] is bool
                  ? item['is_registered'] as bool
                  : null,
              invitedByUserId: apiString(item['invited_by_user_id']),
              isPending: true,
            ),
      ],
      appDownloadUrl: apiString(response.data?['app_download_url']),
    );
  }

  GroupMember _memberFromJson(Map<String, dynamic> json) {
    return GroupMember(
      id: apiString(json['user_id']) ?? apiString(json['id']) ?? '',
      name: apiString(json['name']) ?? apiString(json['user_id']) ?? '',
      avatar: apiString(json['avatar']) ?? apiString(json['image_url']) ?? '',
      role: GroupRole.values.firstWhere(
        (role) => role.name == (apiString(json['role']) ?? 'member'),
        orElse: () => GroupRole.member,
      ),
      phone: apiString(json['phone']) ?? '',
    );
  }

  Group _groupFromJson(Map<String, dynamic> json) {
    return Group.fromJson({
      ...json,
      'id': apiString(json['id']) ?? '',
      'name': apiString(json['name']) ?? '',
      'outings': apiInt(json['outings']),
      'preview': apiString(json['preview']) ?? '',
      'bio': apiString(json['bio']) ?? apiString(json['description']) ?? '',
      'image':
          apiString(json['image_url']) ??
          apiString(json['image']) ??
          apiString(json['coverUrl']) ??
          '',
      'lastMessage': apiString(json['lastMessage']),
      'unread': apiInt(json['unread']),
      'featured': apiBool(json['featured']),
      'decision': apiString(json['decision']),
      'cuserRole':
          apiString(json['cuserRole']) ??
          apiString(json['myRole']) ??
          apiString(json['my_role']),
    });
  }

  AppException _unwrap(DioException error) {
    if (error.error is AppException) return error.error as AppException;
    return ServerException(error.message ?? 'Server error');
  }
}
