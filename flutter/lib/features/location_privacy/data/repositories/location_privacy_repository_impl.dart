import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/cache/personal_location_cache.dart';
import 'package:yalla_5roga/core/error/exception_mapper.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/network/network_info.dart';

import '../../domain/entities/group_location_privacy.dart';
import '../../domain/entities/location_privacy_settings.dart';
import '../../domain/repositories/location_privacy_repository.dart';
import '../datasources/location_privacy_remote_datasource.dart';
import '../models/location_privacy_settings_model.dart';

class LocationPrivacyRepositoryImpl implements LocationPrivacyRepository {
  const LocationPrivacyRepositoryImpl(
    this._remote,
    this._network,
    this._account, {
    this.cache,
  });

  final LocationPrivacyRemoteDataSource _remote;
  final NetworkInfo _network;
  final String? Function() _account;
  final PersonalLocationCache? cache;

  static const _settingsKey = 'privacy-settings';
  static const _groupsKey = 'privacy-groups';
  static const _pendingKey = 'privacy-pending';
  static const _onboardingKey = 'initial-location-required';

  Future<Either<Failure, T>> _request<T>(
    Future<T> Function(String) request,
  ) async {
    final owner = _account();
    if (owner == null) return const Left(AuthFailure());
    try {
      if (!await _network.isConnected) return const Left(NetworkFailure());
      if (_account() != owner) return const Left(AuthFailure());
      final result = await request(owner);
      if (_account() != owner) return const Left(AuthFailure());
      return Right(result);
    } catch (error) {
      return Left(ExceptionMapper.toFailure(error));
    }
  }

  @override
  Future<Either<Failure, LocationPrivacySettings>> getSettings() =>
      _request(_remote.getSettings);

  @override
  Future<Either<Failure, LocationPrivacySettings>> updateVisibility(
    LocationVisibility visibility, {
    LocationVisibility? expected,
  }) => _request(
    (owner) => _remote.updateVisibility(owner, visibility, expected: expected),
  );

  @override
  Future<Either<Failure, LocationPrivacySettings>> grantConsent(
    String acceptedPolicyVersion,
  ) => _request((owner) => _remote.grantConsent(owner, acceptedPolicyVersion));

  @override
  Future<Either<Failure, LocationPrivacySettings>> withdrawConsent() =>
      _request(_remote.withdrawConsent);

  @override
  Future<Either<Failure, Set<String>>> getExcludedGroups() =>
      _request(_remote.getExcludedGroups);

  @override
  Future<Either<Failure, bool>> setGroupExcluded(
    String groupId,
    bool excluded,
  ) => _request((owner) => _remote.setGroupExcluded(owner, groupId, excluded));

  @override
  Future<Either<Failure, List<GroupLocationPrivacy>>> getGroupPrivacy() =>
      _request(_remote.getGroupPrivacy);

  @override
  Future<Either<Failure, LocationVisibility?>> updateGroupPrivacy(
    String groupId,
    LocationVisibility? visibility, {
    LocationVisibility? expected,
  }) => _request(
    (owner) => _remote.updateGroupPrivacy(
      owner,
      groupId,
      visibility,
      expected: expected,
    ),
  );

  @override
  Future<void> cacheSettings(LocationPrivacySettings? settings) async {
    final owner = _account();
    if (owner == null) return;
    await cache?.write(
      owner,
      _settingsKey,
      settings == null ? null : LocationPrivacySettingsModel.toJson(settings),
    );
  }

  Future<void> _writeGroups(
    String owner,
    List<GroupLocationPrivacy> groups,
  ) async {
    await cache?.write(owner, _groupsKey, {
      'groups': groups.map(GroupLocationPrivacyModel.toJson).toList(),
    });
  }

  @override
  Future<void> cacheGroups(List<GroupLocationPrivacy> groups) async {
    final owner = _account();
    if (owner != null) await _writeGroups(owner, groups);
  }

  Future<T?> _read<T>(
    String key,
    T Function(Map<String, dynamic>) parse,
  ) async {
    final owner = _account();
    if (owner == null) return null;
    try {
      final raw = await cache?.read(owner, key);
      return raw == null || _account() != owner ? null : parse(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<LocationPrivacySettings?> readCachedSettings() =>
      _read(_settingsKey, LocationPrivacySettingsModel.fromJson);

  @override
  Future<bool?> readLocationSetupRequired() =>
      _read(_onboardingKey, (data) => data['required'] as bool);

  @override
  Future<void> cacheLocationSetupRequired(bool value) async {
    final owner = _account();
    if (owner != null) {
      await cache?.write(owner, _onboardingKey, {'required': value});
    }
  }

  @override
  Future<List<GroupLocationPrivacy>?> readCachedGroups() =>
      _read(_groupsKey, GroupLocationPrivacyModel.listFromJson);

  @override
  Future<List<PendingLocationPrivacyChange>> readPendingPrivacy() async =>
      await _read(
        _pendingKey,
        (data) => [
          for (final raw in data['changes'] as List<dynamic>)
            PendingLocationPrivacyModel.fromJson(raw as Map<String, dynamic>),
        ],
      ) ??
      const [];

  @override
  Future<bool> savePendingPrivacy(
    List<PendingLocationPrivacyChange> changes,
  ) async {
    final owner = _account();
    if (owner == null) return false;
    return (await cache?.write(
              owner,
              _pendingKey,
              changes.isEmpty
                  ? null
                  : {
                      'changes': changes
                          .map(PendingLocationPrivacyModel.toJson)
                          .toList(),
                    },
            ) ??
            false) &&
        _account() == owner;
  }
}
