import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:yalla_5roga/core/error/failures.dart';

import '../entities/meetup_discovery.dart';
import '../entities/meetup_road_network.dart';

abstract interface class MeetupDiscoveryRepository {
  Future<Either<Failure, MeetupDiscovery>> currentSearch(
    String account,
    String sessionId,
  );

  Future<Either<Failure, MeetupDiscovery>> searchResults(
    String account,
    String sessionId,
    String searchId,
  );

  Future<Either<Failure, MeetupDiscovery>> submitSearch(
    String account,
    String sessionId,
    MeetupSearchCommand command,
  );

  Future<Either<Failure, MeetupRoadNetwork>> roadNetwork(
    String account,
    String sessionId, {
    String? searchId,
    CancelToken? cancelToken,
  });
}
