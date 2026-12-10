import '../../domain/entities/group_location_privacy.dart';
import '../../domain/entities/location_privacy_settings.dart';

abstract final class LocationPrivacySettingsModel {
  static LocationPrivacySettings fromJson(Map<String, dynamic> json) {
    return LocationPrivacySettings(
      visibility: LocationVisibility.fromApi(
        json['globalPrivacy'] ?? json['location_visibility'],
      ),
      automaticUsageEnabled:
          (json['privateRoutingEnabled'] ??
                  json['automatic_meetup_location_usage_enabled'])
              as bool,
      consentAt: switch (json['location_usage_consent_at']) {
        final String date => DateTime.parse(date),
        null => null,
        _ => throw const FormatException('Invalid location consent date'),
      },
      consentPolicyVersion: json['consent_policy_version'] as String?,
      requiredPolicyVersion: json['required_consent_policy_version'] as String,
      updatedAt: DateTime.parse(json['updated_at'] as String),
      onboardingCompleted: json['locationOnboardingCompleted'] as bool?,
      setupStatus: switch (json['setup_status']) {
        'READY' => LocationSetupStatus.ready,
        'CONSENT_REQUIRED' => LocationSetupStatus.consentRequired,
        'STARTING_LOCATION_REQUIRED' =>
          LocationSetupStatus.startingLocationRequired,
        _ => throw const FormatException('Invalid location setup status'),
      },
    );
  }

  static Map<String, dynamic> toJson(LocationPrivacySettings value) => {
    'globalPrivacy': value.visibility.apiValue,
    'privateRoutingEnabled': value.automaticUsageEnabled,
    'location_usage_consent_at': value.consentAt?.toIso8601String(),
    'consent_policy_version': value.consentPolicyVersion,
    'required_consent_policy_version': value.requiredPolicyVersion,
    'updated_at': value.updatedAt.toIso8601String(),
    'locationOnboardingCompleted': value.onboardingCompleted,
    'setup_status': switch (value.setupStatus) {
      LocationSetupStatus.ready => 'READY',
      LocationSetupStatus.consentRequired => 'CONSENT_REQUIRED',
      LocationSetupStatus.startingLocationRequired =>
        'STARTING_LOCATION_REQUIRED',
    },
  };
}

abstract final class GroupLocationPrivacyModel {
  static GroupLocationPrivacy fromJson(Map<String, dynamic> json) =>
      GroupLocationPrivacy(
        groupId: json['groupId'] as String,
        name: json['groupName'] as String,
        imageUrl: json['groupImageUrl'] as String? ?? '',
        override: overrideFromJson(json),
      );

  static LocationVisibility? overrideFromJson(Map<String, dynamic> json) =>
      json['overridePrivacy'] == null
      ? null
      : LocationVisibility.fromApi(json['overridePrivacy']);

  static Map<String, dynamic> toJson(GroupLocationPrivacy value) => {
    'groupId': value.groupId,
    'groupName': value.name,
    'groupImageUrl': value.imageUrl,
    'overridePrivacy': value.override?.apiValue,
  };

  static List<GroupLocationPrivacy> listFromJson(Map<String, dynamic> json) =>
      List.unmodifiable(
        (json['groups'] as List<dynamic>).map(
          (row) => fromJson(row as Map<String, dynamic>),
        ),
      );
}

abstract final class PendingLocationPrivacyModel {
  static PendingLocationPrivacyChange fromJson(Map<String, dynamic> json) =>
      PendingLocationPrivacyChange(
        groupId: json['groupId'] as String?,
        expected: LocationVisibility.fromApi(json['expected']),
        visibility: LocationVisibility.fromApi(json['visibility']),
      );

  static Map<String, dynamic> toJson(PendingLocationPrivacyChange value) => {
    'groupId': value.groupId,
    'expected': value.expected.apiValue,
    'visibility': value.visibility.apiValue,
  };
}
