enum LocationVisibility {
  exact('EXACT'),
  approximate('APPROXIMATE'),
  hidden('HIDDEN');

  const LocationVisibility(this.apiValue);

  final String apiValue;

  static LocationVisibility fromApi(Object? value) => switch (value) {
    'EXACT' => exact,
    'APPROXIMATE' => approximate,
    'HIDDEN' => hidden,
    _ => throw const FormatException('Invalid location visibility'),
  };

  bool isMoreRestrictiveThan(LocationVisibility other) => index > other.index;
}

enum LocationSetupStatus { ready, consentRequired, startingLocationRequired }

class LocationPrivacySettings {
  const LocationPrivacySettings({
    required this.visibility,
    required this.automaticUsageEnabled,
    required this.consentAt,
    required this.consentPolicyVersion,
    required this.requiredPolicyVersion,
    required this.updatedAt,
    required this.setupStatus,
    this.onboardingCompleted,
  });

  static const supportedPolicyVersion = 'smart-meetup-location-v1';

  final LocationVisibility visibility;
  final bool automaticUsageEnabled;
  final DateTime? consentAt;
  final String? consentPolicyVersion;
  final String requiredPolicyVersion;
  final DateTime updatedAt;
  final LocationSetupStatus setupStatus;
  final bool? onboardingCompleted;

  bool get canPresentConsent => requiredPolicyVersion == supportedPolicyVersion;
}
