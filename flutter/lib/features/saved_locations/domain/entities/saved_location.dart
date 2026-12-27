import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';

enum SavedLocationType {
  home,
  work,
  gym,
  university,
  parentsHouse,
  custom;

  String get apiValue => this == parentsHouse ? 'parents_house' : name;

  static SavedLocationType fromApi(String value) =>
      value == 'parents_house' ? parentsHouse : values.byName(value);
}

enum SavedLocationPrivacy {
  private('private'),
  approximate('approximate'),
  authorizedExact('authorized_exact');

  const SavedLocationPrivacy(this.apiValue);

  final String apiValue;

  static SavedLocationPrivacy fromApi(String? value) =>
      values.where((mode) => mode.apiValue == value).firstOrNull ??
      SavedLocationPrivacy.approximate;
}

class SavedLocationGroupPermission {
  const SavedLocationGroupPermission({
    required this.groupId,
    required this.privacyMode,
  });

  final String groupId;
  final SavedLocationPrivacy privacyMode;

  Map<String, Object?> toJson() => {
    'group_id': groupId,
    'privacy_mode': privacyMode.apiValue,
  };
}

class SavedLocationDraft {
  const SavedLocationDraft({
    required this.name,
    required this.type,
    required this.latitude,
    required this.longitude,
    this.approximateArea,
    this.address,
    this.placeId,
    this.preferredTransportationMode,
    this.clearTransportationPreference = false,
    this.privacyMode = SavedLocationPrivacy.approximate,
    this.groupPermissions = const [],
    this.setAsDefault = false,
    this.firstLocationOnly = false,
    this.clientId,
    this.clientEditId,
    this.baseUpdatedAt,
  });

  final String name;
  final SavedLocationType type;
  final double latitude;
  final double longitude;
  final String? approximateArea;
  final String? address;
  final String? placeId;
  final TransportationMode? preferredTransportationMode;
  final bool clearTransportationPreference;
  final SavedLocationPrivacy privacyMode;
  final List<SavedLocationGroupPermission> groupPermissions;
  final bool setAsDefault;
  final bool firstLocationOnly;
  final String? clientId;
  final String? clientEditId;
  final DateTime? baseUpdatedAt;

  bool get isValid =>
      name.trim().isNotEmpty &&
      name.trim().length <= 100 &&
      (approximateArea?.trim().length ?? 0) <= 100 &&
      (address?.trim().length ?? 0) <= 1000 &&
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180;
}

class SavedLocation extends SavedLocationDraft {
  const SavedLocation({
    required this.id,
    required super.name,
    required super.type,
    required super.latitude,
    required super.longitude,
    super.approximateArea,
    super.address,
    super.placeId,
    super.preferredTransportationMode,
    super.privacyMode,
    super.groupPermissions,
    this.isDefault = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final bool isDefault;
  final DateTime createdAt;
  final DateTime updatedAt;

  SavedLocation withDefault(bool value) => value == isDefault
      ? this
      : SavedLocation(
          id: id,
          name: name,
          type: type,
          latitude: latitude,
          longitude: longitude,
          approximateArea: approximateArea,
          address: address,
          placeId: placeId,
          preferredTransportationMode: preferredTransportationMode,
          privacyMode: privacyMode,
          groupPermissions: groupPermissions,
          isDefault: value,
          createdAt: createdAt,
          updatedAt: updatedAt,
        );
}
