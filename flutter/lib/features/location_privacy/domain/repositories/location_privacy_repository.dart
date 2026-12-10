import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/error/failures.dart';

import '../entities/group_location_privacy.dart';
import '../entities/location_privacy_settings.dart';

abstract interface class LocationPrivacyRepository {
  Future<Either<Failure, LocationPrivacySettings>> getSettings();
  Future<Either<Failure, LocationPrivacySettings>> updateVisibility(
    LocationVisibility visibility, {
    LocationVisibility? expected,
  });
  Future<Either<Failure, LocationPrivacySettings>> grantConsent(
    String acceptedPolicyVersion,
  );
  Future<Either<Failure, LocationPrivacySettings>> withdrawConsent();
  Future<Either<Failure, Set<String>>> getExcludedGroups();
  Future<Either<Failure, bool>> setGroupExcluded(String groupId, bool excluded);

  Future<Either<Failure, List<GroupLocationPrivacy>>> getGroupPrivacy();
  Future<Either<Failure, LocationVisibility?>> updateGroupPrivacy(
    String groupId,
    LocationVisibility? visibility, {
    LocationVisibility? expected,
  });

  Future<LocationPrivacySettings?> readCachedSettings();
  Future<void> cacheSettings(LocationPrivacySettings? settings);
  Future<bool?> readLocationSetupRequired();
  Future<void> cacheLocationSetupRequired(bool value);
  Future<List<GroupLocationPrivacy>?> readCachedGroups();
  Future<void> cacheGroups(List<GroupLocationPrivacy> groups);
  Future<List<PendingLocationPrivacyChange>> readPendingPrivacy();
  Future<bool> savePendingPrivacy(List<PendingLocationPrivacyChange> changes);
}
