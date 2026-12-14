import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/password_recovery_provider.dart';

class _Repository extends Fake implements AuthRepository {
  int starts = 0;
  String? verifiedRequest;
  String? verifiedSession;

  @override
  Future<Either<Failure, String>> startPasswordRecovery(String phone) async =>
      Right('request-${++starts}');

  @override
  Future<Either<Failure, String>> verifyPasswordRecovery({
    required String requestToken,
    required String phoneProof,
  }) async {
    verifiedRequest = requestToken;
    verifiedSession = phoneProof;
    return const Right('reset-token');
  }
}

void main() {
  test('recovery requires a request and a verified WhatsApp proof', () async {
    final repository = _Repository();
    final recovery = PasswordRecoveryProvider(repository);
    expect(await recovery.verify('id.credential'), isFalse);
    expect(await recovery.send('+201001234567'), isTrue);
    expect(recovery.verified, isFalse);
    expect(await recovery.verify('id.credential'), isTrue);
    expect(repository.verifiedRequest, 'request-1');
    expect(repository.verifiedSession, 'id.credential');
    expect(recovery.verified, isTrue);
    recovery.restart();
    expect(recovery.verified, isFalse);
    recovery.dispose();
  });
}
