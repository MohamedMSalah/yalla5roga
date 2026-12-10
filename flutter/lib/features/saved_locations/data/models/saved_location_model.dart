import 'package:yalla_5roga/features/transportation/data/models/transportation_preference_model.dart';

import '../../domain/entities/saved_location.dart';

abstract final class SavedLocationModel {
  static SavedLocation fromJson(Map<String, dynamic> json) => SavedLocation(
    id: json['id'] as String,
    name: json['name'] as String,
    type: SavedLocationType.fromApi(json['location_type'] as String),
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    approximateArea: json['approximate_area'] as String?,
    address: json['address'] as String?,
    placeId: json['place_id'] as String?,
    isDefault: json['is_default'] == true,
    preferredTransportationMode: TransportationPreferenceModel.modeFromJson(
      json['preferred_transportation_mode'],
    ),
    privacyMode: SavedLocationPrivacy.fromApi(
      json['privacy_mode'] as String?,
    ),
    groupPermissions: _permissionsFromJson(json['group_permissions']),
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );

  static Map<String, Object?> toJson(SavedLocationDraft draft) => {
    'name': draft.name.trim(),
    'location_type': draft.type.apiValue,
    'latitude': draft.latitude,
    'longitude': draft.longitude,
    'approximate_area': draft.approximateArea?.trim(),
    'address': draft.address?.trim(),
    'place_id': draft.placeId,
    'privacy_mode': draft.privacyMode.apiValue,
    'group_permissions': [
      for (final permission in draft.groupPermissions) permission.toJson(),
    ],
    if (draft.setAsDefault) 'set_as_default': true,
    if (draft.clientId != null) 'client_id': draft.clientId,
    if (draft.clientEditId != null) 'client_edit_id': draft.clientEditId,
    if (draft.baseUpdatedAt != null)
      'base_updated_at': draft.baseUpdatedAt!.toUtc().toIso8601String(),
    if (draft.clearTransportationPreference ||
        draft.preferredTransportationMode != null)
      ...TransportationPreferenceModel.locationPatch(
        draft.preferredTransportationMode,
      ),
  };

  static SavedLocationDraft draftFromJson(Map<String, dynamic> json) =>
      SavedLocationDraft(
        name: json['name'] as String,
        type: SavedLocationType.fromApi(json['location_type'] as String),
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        approximateArea: json['approximate_area'] as String?,
        address: json['address'] as String?,
        placeId: json['place_id'] as String?,
        preferredTransportationMode: TransportationPreferenceModel.modeFromJson(
          json['preferred_transportation_mode'],
        ),
        clearTransportationPreference:
            json.containsKey('preferred_transportation_mode') &&
            json['preferred_transportation_mode'] == null,
        privacyMode: SavedLocationPrivacy.fromApi(
          json['privacy_mode'] as String?,
        ),
        groupPermissions: _permissionsFromJson(json['group_permissions']),
        setAsDefault: json['set_as_default'] == true,
        clientId: json['client_id'] as String?,
        clientEditId: json['client_edit_id'] as String?,
        baseUpdatedAt: DateTime.tryParse(
          json['base_updated_at'] as String? ?? '',
        ),
      );

  static Map<String, Object?> snapshot(SavedLocation location) => {
    ...toJson(location),
    'id': location.id,
    'is_default': location.isDefault,
    'created_at': location.createdAt.toIso8601String(),
    'updated_at': location.updatedAt.toIso8601String(),
  };

  static List<SavedLocationGroupPermission> _permissionsFromJson(
    Object? value,
  ) => [
    if (value is List)
      for (final item in value)
        if (item is Map)
          SavedLocationGroupPermission(
            groupId: item['group_id'] as String,
            privacyMode: SavedLocationPrivacy.fromApi(
              item['privacy_mode'] as String?,
            ),
          ),
  ];
}
