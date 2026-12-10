import 'location_privacy_settings.dart';

class GroupLocationPrivacy {
  const GroupLocationPrivacy({
    required this.groupId,
    required this.name,
    required this.imageUrl,
    required this.override,
  });

  final String groupId;
  final String name;
  final String imageUrl;
  final LocationVisibility? override;

  LocationVisibility effective(LocationVisibility global) => override ?? global;

  GroupLocationPrivacy withOverride(LocationVisibility? visibility) =>
      GroupLocationPrivacy(
        groupId: groupId,
        name: name,
        imageUrl: imageUrl,
        override: visibility,
      );
}

/// A conditional, more restrictive change queued for the signed-in account.
class PendingLocationPrivacyChange {
  const PendingLocationPrivacyChange({
    required this.expected,
    required this.visibility,
    this.groupId,
  });

  final String? groupId;
  final LocationVisibility expected;
  final LocationVisibility visibility;
}
