import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/error/failures.dart';

import '../entities/meetup_transportation.dart';
import '../repositories/meetup_transportation_repository.dart';

class GetMeetupTransportation {
  const GetMeetupTransportation(this.repository);

  final MeetupTransportationRepository repository;

  Future<Either<Failure, List<MeetupTransportationOption>>> call(
    String account,
    MeetupTransportationRequest request, {
    required Future<void> cancelled,
  }) => repository.transportation(account, request, cancelled: cancelled);
}
