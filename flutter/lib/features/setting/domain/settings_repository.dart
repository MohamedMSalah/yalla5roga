import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/error/failures.dart';

abstract interface class SettingsRepository {
  Future<Either<Failure, String>> submit(
    String account,
    Map<String, dynamic> feedback,
  );
}
