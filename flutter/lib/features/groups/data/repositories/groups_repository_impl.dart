import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/core/cache/cache_policy.dart';
import 'package:yalla_5roga/core/cache/cached_remote.dart';
import 'package:yalla_5roga/core/cache/ttl_cache.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/network/remote_guard.dart';
import 'package:yalla_5roga/features/groups/data/datasources/groups_remote_datasource.dart';
import 'package:yalla_5roga/features/groups/domain/entities/create_group_result.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_invitee_lookup.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_invite_result.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';

class GroupsRepositoryImpl
    implements GroupsRepository, GroupActivityRepository {
  GroupsRepositoryImpl({
    required this.remote,
    required this.networkInfo,
    required this.currentUserId,
  });

  final GroupsDataSource remote;
  final NetworkInfo networkInfo;

  /// Firebase UID for Phase A leave via DELETE .../members/:userId.
  final String? Function() currentUserId;

  int _cacheGeneration = 0;
  String get _groupsKey => 'groups:${currentUserId()}:$_cacheGeneration';
  String _groupKey(String id) => '$_groupsKey:group:$id';
  final _groupsCache = TtlCache<List<Group>>(ttl: CachePolicy.groups);
  final _groupCache = TtlCache<Group>(ttl: CachePolicy.groups);

  @override
  Future<Either<Failure, void>> deleteGroup(String id) async {
    final result = await guardRemote(
      networkInfo,
      () => remote.deleteGroup(id),
      reason: 'deleteGroup',
    );
    if (result.isRight()) {
      _groupsCache.invalidate();
      _groupCache.invalidate(_groupKey(id));
    }
    return result;
  }

  @override
  Future<Either<Failure, List<Group>>> getGroups({bool forceRefresh = false}) {
    return cachedRemote(
      networkInfo: networkInfo,
      cache: _groupsCache,
      key: _groupsKey,
      forceRefresh: forceRefresh,
      reason: 'getGroups',
      offlineRead: true,
      feature: 'groups',
      source: 'GroupsRepositoryImpl',
      fetch: () async {
        final groups = await remote.getGroups();
        return [for (final group in groups) _withCallerRole(group)];
      },
    );
  }

  @override
  Future<Either<Failure, Group>> getGroup(
    String groupId, {
    bool forceRefresh = false,
    bool allowStale = true,
  }) {
    final generation = _cacheGeneration;
    final uid = currentUserId();
    Future<Group> fetch() async =>
        _withCallerRole(await remote.getGroup(groupId));

    if (!allowStale) {
      return guardRemote(networkInfo, fetch, reason: 'getGroup');
    }
    return cachedRemote(
      networkInfo: networkInfo,
      cache: _groupCache,
      key: _groupKey(groupId),
      forceRefresh: forceRefresh,
      reason: 'getGroup',
      offlineRead: true,
      feature: 'groups',
      source: 'GroupsRepositoryImpl',
      fetch: fetch,
    ).then((result) {
      if (generation == _cacheGeneration && uid == currentUserId()) {
        result.fold(
          (failure) {
            if (failure.statusCode == 403 || failure.statusCode == 404) {
              _groupCache.invalidate(_groupKey(groupId));
              _groupsCache.invalidate(_groupsKey);
            }
          },
          (group) {
            _groupsCache.updateExisting(
              _groupsKey,
              (listed) => [
                if (!listed.any((item) => item.id == group.id)) group,
                for (final item in listed) item.id == group.id ? group : item,
              ],
            );
          },
        );
      }
      return result;
    });
  }

  @override
  Future<Either<Failure, Map<String, GroupActivity>>> getActivity(
    Set<String> ids,
  ) async {
    final key = _groupsKey;
    final result = await guardRemote(
      networkInfo,
      () => (remote as GroupsRemoteDataSource).getActivity(ids),
      reason: 'getGroupActivity',
    );
    if (key == _groupsKey) {
      result.fold((_) {}, (activity) {
        _groupsCache.updateExisting(
          key,
          (groups) => [
            for (final group in groups)
              if (activity[group.id] case final updated?)
                group.copyWith(activity: updated)
              else if (!ids.contains(group.id))
                group,
          ],
        );
      });
    }
    return result;
  }

  @override
  Future<Either<Failure, void>> recordActivity(
    GroupActivityView view,
    String uid,
  ) => guardRemote(
    networkInfo,
    () => (remote as GroupsRemoteDataSource).recordActivity(view, uid),
    reason: 'recordGroupActivity',
  );

  Group _withCallerRole(Group group) {
    final uid = currentUserId();
    if (uid == null || uid.isEmpty) return group;
    final me = group.memberById(uid);
    if (me == null) return group;
    return group.copyWith(cuserRole: me.role);
  }

  @override
  Future<Either<Failure, Group>> createGroup(Group group) async {
    final result = await guardRemote(
      networkInfo,
      () => remote.createGroup(group),
      reason: 'createGroup',
    );
    result.fold((_) {}, (created) {
      _groupCache.set(_groupKey(created.id), created);
      _groupsCache.invalidate(_groupsKey);
    });
    return result;
  }

  @override
  Future<Either<Failure, GroupInviteeLookupSummary>> lookupInvitees(
    List<String> phones,
  ) {
    return guardRemote(
      networkInfo,
      () => remote.lookupInvitees(phones),
      reason: 'lookupGroupInvitees',
    );
  }

  @override
  Future<Either<Failure, CreateGroupResult>> createGroupWithInvitations(
    Group group, {
    required String createRequestKey,
    required List<String> inviteePhones,
  }) async {
    final result = await guardRemote(
      networkInfo,
      () => remote.createGroupWithInvitations(
        group,
        createRequestKey: createRequestKey,
        inviteePhones: inviteePhones,
      ),
      reason: 'createGroupWithInvitations',
    );
    result.fold((_) {}, (created) {
      _groupCache.set(_groupKey(created.group.id), created.group);
      _groupsCache.invalidate(_groupsKey);
    });
    return result;
  }

  @override
  Future<Either<Failure, Group>> updateGroup(
    String groupId, {
    String? name,
    String? bio,
    String? image,
  }) async {
    final result = await guardRemote(
      networkInfo,
      () => remote.updateGroup(groupId, name: name, bio: bio, image: image),
      reason: 'updateGroup',
    );
    if (result.isRight()) {
      _groupCache.invalidate(_groupKey(groupId));
      _groupsCache.invalidate(_groupsKey);
    }
    return result;
  }

  @override
  Future<Either<Failure, Group>> addMember(
    String groupId,
    GroupMember member,
  ) async {
    final result = await guardRemote(
      networkInfo,
      () => remote.addMember(groupId, member),
      reason: 'addMember',
    );
    result.fold((_) {}, (updated) {
      _groupCache.set(_groupKey(updated.id), updated);
      _groupsCache.invalidate(_groupsKey);
    });
    return result;
  }

  @override
  Future<Either<Failure, GroupInviteResult>> inviteByPhone({
    required String groupId,
    required String phoneNumber,
    bool whatsappOptIn = false,
  }) async {
    final result = await guardRemote(
      networkInfo,
      () => remote.inviteByPhone(
        groupId: groupId,
        phoneNumber: phoneNumber,
        whatsappOptIn: whatsappOptIn,
      ),
      reason: 'inviteByPhone',
    );
    if (result.isRight()) {
      _groupCache.invalidate(_groupKey(groupId));
      _groupsCache.invalidate(_groupsKey);
    }
    return result;
  }

  @override
  Future<Either<Failure, Group>> removeMember(
    String groupId,
    String memberId, {
    bool pending = false,
  }) async {
    final result = await guardRemote(
      networkInfo,
      () => remote.removeMember(groupId, memberId, pending: pending),
      reason: 'removeMember',
    );
    result.fold((_) {}, (updated) {
      _groupCache.set(_groupKey(updated.id), updated);
      _groupsCache.invalidate(_groupsKey);
    });
    return result;
  }

  @override
  Future<Either<Failure, void>> leaveGroup(String groupId) async {
    final uid = currentUserId();
    if (uid == null || uid.isEmpty) {
      return const Left(AuthFailure('Not signed in'));
    }
    final result = await guardRemote(
      networkInfo,
      () => remote.leaveGroup(groupId, uid),
      reason: 'leaveGroup',
    );
    result.fold((_) {}, (_) {
      _groupCache.invalidate(_groupKey(groupId));
      _groupsCache.invalidate(_groupsKey);
    });
    return result;
  }

  @override
  GroupMember? memberById(String id) => remote.memberById(id);

  @override
  GroupMember? memberByPhone(String phone) => remote.memberByPhone(phone);

  @override
  String groupsForMember(String id) => remote.groupsForMember(id);

  @override
  List<GroupMember> get contacts => remote.contacts;

  @override
  void clearCache() {
    _cacheGeneration++;
    _groupsCache.invalidate();
    _groupCache.invalidate();
  }
}
