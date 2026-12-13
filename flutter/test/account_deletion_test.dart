import 'package:dartz/dartz.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_local_datasource.dart';
import 'package:yalla_5roga/features/outings/data/datasources/saved_outings_local_datasource.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/features/auth/data/datasources/auth_local_datasource.dart';
import 'package:yalla_5roga/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:yalla_5roga/features/auth/data/datasources/firebase_auth_service.dart';
import 'package:yalla_5roga/features/auth/data/models/auth_session_model.dart';
import 'package:yalla_5roga/features/auth/data/models/user_model.dart';
import 'package:yalla_5roga/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';

class _Repository extends Fake implements AuthRepository {
  User? cached = const User(
    id: 'old-id',
    name: 'Old account',
    phone: '+201001234567',
    hasPassword: true,
    locationOnboardingCompleted: true,
  );
  final calls = <String>[];

  @override
  bool get hasFirebaseSession => cached != null;

  @override
  Future<Either<Failure, User>> getCachedUser() async => Right(cached!);

  @override
  Future<Either<Failure, void>> deleteAccount({
    String? currentPassword,
    String? verificationId,
    String? smsCode,
  }) async {
    expect(currentPassword, 'test-password');
    calls.add('delete');
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> logout() async {
    calls.add('logout');
    cached = null;
    return const Right(null);
  }
}

const _phone = '+201001234567';

class _NewFirebaseUser extends Fake implements fb.User {
  @override
  String get uid => 'new-id';
  @override
  String get phoneNumber => _phone;
  @override
  String? get photoURL => null;
}

class _FirebaseCredential extends Fake implements fb.UserCredential {}

class _FirebaseService extends Fake implements FirebaseAuthService {
  @override
  fb.User get currentUser => _NewFirebaseUser();

  @override
  Future<String> verifyPhoneOtpThenSignOut({
    required String verificationId,
    required String smsCode,
  }) async => 'verified-new-uid';

  @override
  Future<fb.UserCredential> signInWithCustomToken(String token) async =>
      _FirebaseCredential();

  @override
  Future<String> idToken({bool forceRefresh = false}) async => 'token';
}

class _Reachable extends Fake implements NetworkInfo {
  @override
  Future<bool> get isConnected async => true;
}

class _SignupRemote extends Fake implements AuthRemoteDataSource {
  @override
  Future<AuthSessionModel> signup({
    required String name,
    required String password,
    required String phone,
    required String phoneVerificationToken,
  }) async => AuthSessionModel(
    idToken: 'token',
    refreshToken: 'refresh',
    expiresIn: '3600',
    uid: 'new-id',
    customToken: 'custom',
    user: UserModel(id: 'new-id', name: name, phone: phone),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('account cleanup removes private drafts and chat for one UID', () async {
    const origin = 'https://test.example';
    const oldUid = 'old-id';
    const newUid = 'new-id';
    const chatKey = AppConstants.outingChatMessagesKey;
    const draftKey = AppConstants.outingDraftsKey;
    SharedPreferences.setMockInitialValues({
      '$chatKey:$origin:$oldUid': '{}',
      '$draftKey:$origin:$oldUid': '[]',
      '$chatKey:$origin:$newUid': '{}',
      '$draftKey:$origin:$newUid': '[]',
      'public-catalog-test-entry': 'installed',
    });
    final preferences = await SharedPreferences.getInstance();
    final chat = OutingChatLocalDataSourceImpl(
      preferences,
      userId: () => newUid,
      origin: origin,
    );
    final outings = SavedOutingsLocalDataSourceImpl(
      preferences,
      userId: () => newUid,
      origin: origin,
    );
    await chat.clearAccount(oldUid);
    await outings.clearAccount(oldUid);
    expect(preferences.containsKey('$chatKey:$origin:$oldUid'), isFalse);
    expect(preferences.containsKey('$draftKey:$origin:$oldUid'), isFalse);
    expect(preferences.containsKey('$chatKey:$origin:$newUid'), isTrue);
    expect(preferences.containsKey('$draftKey:$origin:$newUid'), isTrue);
    expect(preferences.getString('public-catalog-test-entry'), 'installed');
  });

  test(
    'signup with a fresh UID ignores any stale private profile fallback',
    () async {
      SharedPreferences.setMockInitialValues({});
      final local = AuthLocalDataSourceImpl(
        await SharedPreferences.getInstance(),
      );
      await local.cacheUser(
        const UserModel(
          id: 'old-id',
          name: 'Deleted account',
          phone: _phone,
          email: 'previous@example.invalid',
          imageUrl: 'private-image-of-old-account',
          hasPassword: true,
          locationOnboardingCompleted: true,
        ),
      );
      final repository = AuthRepositoryImpl(
        remote: _SignupRemote(),
        local: local,
        networkInfo: _Reachable(),
        firebaseAuth: _FirebaseService(),
      );
      final result = await repository.register(
        name: 'Fresh account',
        password: 'test-password',
        phone: _phone,
        verificationId: 'new-session',
        smsCode: '123456',
      );
      final fresh = result.fold(
        (failure) => throw StateError(failure.message),
        (user) => user,
      );
      expect(fresh.id, 'new-id');
      expect(fresh.phone, _phone);
      expect(fresh.email, isNull);
      expect(fresh.imageUrl, isNull);
      expect(fresh.hasPassword, isFalse);
      // Fresh registration requires setup even when the deleted profile completed it.
      expect(fresh.locationOnboardingCompleted, isFalse);
      expect(fresh.isLegacyLocationSetupSession, isFalse);
      expect((await local.getCachedUser()).id, 'new-id');
    },
  );

  test('accepted deletion signs out and purges only the old account', () async {
    final repository = _Repository();
    final auth = AuthProvider(
      repository: repository,
      purgeDeletedAccount: (id) async {
        expect(id, 'old-id');
        repository.calls.add('purge');
      },
    );
    addTearDown(auth.dispose);
    await auth.restoreSession();
    expect(auth.isAuthenticated, isTrue);
    expect(await auth.deleteAccount(currentPassword: 'test-password'), isTrue);
    expect(repository.calls, ['delete', 'logout', 'purge']);
    expect(auth.user, isNull);
    expect(auth.isAuthenticated, isFalse);
    expect(repository.hasFirebaseSession, isFalse);
    expect(auth.otpSent, isFalse);
    expect(auth.isLogin, isTrue);

    repository.cached = const User(
      id: 'new-id',
      name: 'New account',
      phone: '+201001234567',
      locationOnboardingCompleted: false,
    );
    await auth.restoreSession();
    expect(auth.user?.id, 'new-id');
    expect(auth.user?.locationOnboardingCompleted, isFalse);
  });
}
