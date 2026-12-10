import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/core/cache/personal_location_cache.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/routing_capabilities.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/domain/repositories/transportation_preferences_repository.dart';
import 'package:yalla_5roga/features/transportation/presentation/providers/transportation_preferences_provider.dart';

void main() {
  sqfliteFfiInit();

  test(
    'concurrent privacy and transportation reads share one account request',
    () async {
      final dio = Dio();
      addTearDown(dio.close);
      final firstRequest = Completer<void>();
      final release = Completer<void>();
      var networkRequests = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            if (networkRequests++ == 0) firstRequest.complete();
            await release.future;
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: request,
                data: {
                  'success': true,
                  'data': {'defaultTransportation': 'CAR'},
                },
              ),
            );
          },
        ),
      );
      final api = ApiClient(dio);
      Future<Response<Map<String, dynamic>>> read(String account) =>
          api.get<Map<String, dynamic>>(
            '/api/users/cuser/location-preferences',
            options: Options(extra: {expectedUserIdKey: account}),
            useSnapshots: false,
            coalesce: true,
          );

      final settings = read('account');
      await firstRequest.future;
      final transport = read('account');
      final separate = read('different');
      release.complete();
      await Future.wait([settings, transport, separate]);
      expect(networkRequests, 2);
      await read('account');
      expect(networkRequests, 3);
    },
  );

  test(
    'a persisted transportation selection does not overwrite another device',
    () async {
      final database = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
      );
      addTearDown(database.close);
      await database.execute(PersonalLocationCache.createTable);
      final cache = PersonalLocationCache(
        () => 'account',
        'stage',
        database: database,
      );
      final remote = _Transport();
      final first = TransportationPreferencesProvider(
        remote,
        'account',
        cache: cache,
      );
      await first.refresh();
      remote.online = false;
      await first.update(TransportationMode.walking);
      expect(first.pendingSynchronization, isTrue);
      first.dispose();

      final next = TransportationPreferencesProvider(
        remote,
        'account',
        cache: cache,
      );
      addTearDown(next.dispose);
      await next.refresh();
      expect(next.preference?.defaultMode, TransportationMode.walking);
      expect(next.pendingSynchronization, isTrue);
      remote.mode = TransportationMode.bicycle;
      remote.online = true;
      await next.refreshLoaded();
      expect(next.preference?.defaultMode, TransportationMode.bicycle);
      expect(next.pendingSynchronization, isFalse);
      expect(remote.successfulWrites, 0);
    },
  );
}

class _Transport implements TransportationPreferencesRepository {
  bool online = true;
  var mode = TransportationMode.car;
  var successfulWrites = 0;

  @override
  Future<Either<Failure, List<RoutingCapabilities>>>
  getRoutingCapabilities() async => const Right([]);

  @override
  Future<Either<Failure, TransportationPreference>>
  getTransportationPreference() async => online
      ? Right(TransportationPreference(defaultMode: mode))
      : const Left(NetworkFailure());

  @override
  Future<Either<Failure, TransportationPreference>>
  updateTransportationPreference(
    TransportationMode? value, {
    TransportationPreference? expected,
  }) async {
    if (!online) return const Left(NetworkFailure());
    successfulWrites++;
    mode = value ?? TransportationMode.car;
    return Right(TransportationPreference(defaultMode: mode));
  }
}
