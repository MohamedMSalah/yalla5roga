import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_remote_datasource.dart';
import 'package:yalla_5roga/features/groups/data/datasources/groups_remote_datasource.dart';
import 'package:yalla_5roga/features/groups/data/repositories/groups_repository_impl.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/notifications_remote_datasource.dart';
import 'package:yalla_5roga/features/outings/data/datasources/outings_remote_datasource.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';

void main() {
  test('social adapters use live loopback HTTP and V2 persistence', () async {
    final env = Platform.environment;
    final origin = Uri.parse(env['YALLA_SMOKE_API_ORIGIN']!);
    expect(origin.scheme, 'http');
    expect(origin.host, '127.0.0.1');
    expect(origin.hasPort, isTrue);
    final member = env['YALLA_SMOKE_MEMBER_ID']!;
    final groupId = env['YALLA_SMOKE_GROUP_ID']!;
    final outingId = env['YALLA_SMOKE_OUTING_ID']!;
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = previousOverrides);
    final dio = Dio(
      BaseOptions(
        baseUrl: origin.origin,
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 10),
        headers: {
          'Authorization': 'Bearer ${env['YALLA_SMOKE_MEMBER_TOKEN']!}',
        },
      ),
    );
    addTearDown(dio.close);
    final client = ApiClient(dio);

    final shell = ShellProvider();
    addTearDown(shell.dispose);
    final groups = GroupsProvider(
      repository: GroupsRepositoryImpl(
        remote: GroupsRemoteDataSource(client),
        networkInfo: const _LoopbackNetwork(),
        currentUserId: () => member,
      ),
      shell: shell,
    );
    addTearDown(groups.dispose);
    await groups.loadGroups(forceRefresh: true);
    expect(groups.listedGroup(groupId)?.cuserRole, GroupRole.member);
    expect(groups.activityFor(groupId), (chat: 0, outings: 1, voting: 1));
    await groups.ensureGroupLoaded(groupId, allowStale: false);
    expect(
      groups.findById(groupId)?.members.map((person) => person.id),
      contains(member),
    );

    final outings = OutingsRemoteDataSource(client);
    final initial = await outings.reloadOutingDetails(outingId);
    final ballot = initial.votesByOuting[outingId]!;
    final optionId = ballot.options.first.placeId;
    expect(ballot.roundNumber, 1);
    expect(
      initial.attendanceByOuting[outingId]?[member],
      AttendanceStatus.unset,
    );
    final current = await outings.setBallot(outingId, {
      optionId,
    }, roundNumber: ballot.roundNumber);
    expect(current.votesByOuting[outingId]?.cuserOptionIds, [optionId]);
    final attendance = await outings.setAttendance(
      outingId: outingId,
      memberId: member,
      status: AttendanceStatus.maybe,
    );
    expect(
      attendance.attendanceByOuting[outingId]?[member],
      AttendanceStatus.maybe,
    );
    expect(attendance.votesByOuting[outingId]?.cuserOptionIds, [optionId]);

    final chat = OutingChatRemoteDataSourceImpl(client);
    final sent = await chat.sendMessage(
      outingId: outingId,
      text: 'Flutter loopback smoke',
      senderName: 'Smoke member',
      senderId: member,
      clientMessageId: '37b25306-111d-4161-a774-b5837a02053a',
    );
    expect((await chat.getMessages(outingId)).messages.single.id, sent.id);
    expect((await chat.markRead(outingId)).outingId, outingId);

    final inbox = await NotificationsRemoteDataSourceImpl(client)
        .getSyncPage(member, 0);
    expect(
      inbox.events.map((event) => event.notification?.outingId),
      contains(outingId),
    );
  }, skip: Platform.environment['YALLA_SMOKE_API_ORIGIN'] == null);
}

class _LoopbackNetwork implements NetworkInfo {
  const _LoopbackNetwork();

  @override
  Future<bool> get isConnected async => true;
}
