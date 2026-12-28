import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/error/exception_mapper.dart';

import '../domain/settings_repository.dart';
import 'settings_remote.dart';

class SettingsRepositoryImpl implements SettingsRepository {
  const SettingsRepositoryImpl(this.remote);
  final SettingsRemote remote;
  @override
  Future<Either<Failure, String>> submit(
    String account,
    Map<String, dynamic> feedback,
  ) async {
    try {
      final data = await remote.post(account, feedback);
      final ref = data['reference'] as String;
      if (ref.isEmpty) throw const FormatException();
      return Right(ref);
    } catch (error) {
      return Left(ExceptionMapper.toFailure(error));
    }
  }
}
