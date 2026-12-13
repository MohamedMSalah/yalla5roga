import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/features/auth/data/datasources/auth_local_datasource.dart';
import 'package:yalla_5roga/features/auth/data/models/user_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const oldProfile = {'id': 'fixture', 'name': 'An existing user', 'phone': ''};

  test(
    'a restored old profile retains offline eligibility across cache writes',
    () async {
      SharedPreferences.setMockInitialValues({
        AppConstants.userCacheKey: jsonEncode(oldProfile),
      });
      final local = AuthLocalDataSourceImpl(
        await SharedPreferences.getInstance(),
      );

      final restored = await local.getCachedUser();
      expect(restored.isLegacyLocationSetupSession, isTrue);
      expect(restored.locationOnboardingCompleted, isNull);
      await local.cacheUser(
        UserModel.fromEntity(restored.copyWith(name: 'Updated')),
      );
      expect(
        (await local.getCachedUser()).isLegacyLocationSetupSession,
        isTrue,
      );

      final pending = UserModel.fromEntity(
        restored.copyWith(locationOnboardingCompleted: false),
      );
      await local.cacheUser(pending);
      final afterRegistration = await local.getCachedUser();
      expect(afterRegistration.isLegacyLocationSetupSession, isFalse);
      expect(afterRegistration.locationOnboardingCompleted, isFalse);
    },
  );

  test('a missing setup field on a fresh sign-in does not grant offline eligibility', () async {
    SharedPreferences.setMockInitialValues({});
    final local = AuthLocalDataSourceImpl(
      await SharedPreferences.getInstance(),
    );

    final remoteProfile = UserModel.fromJson(oldProfile);
    expect(remoteProfile.isLegacyLocationSetupSession, isFalse);
    await local.cacheUser(remoteProfile);
    final restored = await local.getCachedUser();
    expect(restored.isLegacyLocationSetupSession, isFalse);
    expect(restored.locationOnboardingCompleted, isNull);
  });
}
