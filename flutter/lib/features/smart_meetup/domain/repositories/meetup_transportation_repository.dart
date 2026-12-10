import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/error/failures.dart';

import '../entities/meetup_transportation.dart';

abstract interface class MeetupTransportationRepository {
  Future<Either<Failure, List<MeetupTransportationOption>>> transportation(
    String account,
    MeetupTransportationRequest request, {
    required Future<void> cancelled,
  });
}
