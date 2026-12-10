import 'package:dio/dio.dart';
import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';

import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/routing_capabilities.dart';
import 'package:yalla_5roga/features/transportation/data/models/transportation_preference_model.dart';
import 'package:yalla_5roga/features/transportation/data/models/routing_capabilities_model.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import '../../domain/repositories/saved_location_local_store.dart';
import '../models/default_starting_location_model.dart';
import '../models/saved_location_model.dart';

class SavedLocationsRemoteDataSource {
  const SavedLocationsRemoteDataSource(this._api);

  final ApiClient _api;

  Options _bound(String owner) => Options(extra: {expectedUserIdKey: owner});

  Future<Object?> _read(
    String owner,
    String path, {
    bool coalesce = false,
  }) async {
    final response = await _api.get<Map<String, dynamic>>(
      path,
      options: _bound(owner),
      useSnapshots: false,
      coalesce: coalesce,
    );
    return _payload(response);
  }

  Object? _payload(Response<Map<String, dynamic>> response) {
    final json = response.data;
    if (json == null || json['success'] != true || !json.containsKey('data')) {
      throw const FormatException('Invalid saved locations response');
    }
    return json['data'];
  }

  Future<SavedLocationSnapshot> load(String owner) async {
    final data =
        await _read(owner, ApiConstants.savedLocations) as Map<String, dynamic>;
    return (
      locations: List<SavedLocation>.unmodifiable(
        (data['locations'] as List).map(
          (item) => SavedLocationModel.fromJson(item as Map<String, dynamic>),
        ),
      ),
      defaultLocation: _readDefault(data),
    );
  }

  DefaultStartingLocation? _readDefault(Map<String, dynamic> data) =>
      switch (data['defaultLocation']) {
        final Map<String, dynamic> selected =>
          DefaultStartingLocationModel.fromJson(selected),
        _ => null,
      };

  Future<SavedLocation> get(String owner, String id) async =>
      SavedLocationModel.fromJson(
        await _read(owner, ApiConstants.savedLocation(id))
            as Map<String, dynamic>,
      );

  Future<SavedLocation> create(String owner, SavedLocationDraft draft) async {
    final response = await _api.post<Map<String, dynamic>>(
      ApiConstants.savedLocations,
      data: SavedLocationModel.toJson(draft),
      options: _bound(owner),
    );
    return SavedLocationModel.fromJson(
      _payload(response) as Map<String, dynamic>,
    );
  }

  Future<SavedLocation> update(
    String owner,
    String id,
    SavedLocationDraft draft,
  ) async {
    final response = await _api.patch<Map<String, dynamic>>(
      ApiConstants.savedLocation(id),
      data: SavedLocationModel.toJson(draft),
      options: _bound(owner),
    );
    return SavedLocationModel.fromJson(
      _payload(response) as Map<String, dynamic>,
    );
  }

  Future<DefaultStartingLocation?> delete(String owner, String id) async {
    final response = await _api.delete<Map<String, dynamic>>(
      ApiConstants.savedLocation(id),
      options: _bound(owner),
    );
    return _readDefault(_payload(response) as Map<String, dynamic>);
  }

  Future<DefaultStartingLocation> setDefault(
    String owner,
    StartingLocationSource source,
    String id,
  ) async {
    final personal = source == StartingLocationSource.savedLocation;
    final response = await _api.put<Map<String, dynamic>>(
      personal
          ? ApiConstants.currentUserDefaultLocation
          : ApiConstants.defaultStartingLocation,
      data: personal
          ? {'locationId': id}
          : DefaultStartingLocationModel.selection(source, id),
      options: _bound(owner),
    );
    final payload = _payload(response) as Map<String, dynamic>;
    if (!personal) return DefaultStartingLocationModel.fromJson(payload);
    return _readDefault(payload) ??
        (throw const FormatException('Missing default location'));
  }

  Future<TransportationPreference> getTransportationPreference(
    String owner,
  ) async => _transportation(
    await _read(owner, ApiConstants.locationPreferences, coalesce: true),
  );

  TransportationPreference _transportation(Object? payload) {
    final data = payload as Map<String, dynamic>;
    return TransportationPreference(
      defaultMode:
          TransportationPreferenceModel.modeFromJson(
            data['defaultTransportation'],
          ) ??
          TransportationMode.car,
    );
  }

  Future<TransportationPreference> updateTransportationPreference(
    String owner,
    TransportationMode? mode, {
    TransportationPreference? expected,
  }) async {
    final response = await _api.put<Map<String, dynamic>>(
      '${ApiConstants.locationPreferences}/transportation',
      data: {
        'transportation': (mode ?? TransportationMode.car).code,
        if (expected != null)
          'expectedTransportation':
              (expected.defaultMode ?? TransportationMode.car).code,
      },
      options: _bound(owner),
    );
    return _transportation(_payload(response));
  }

  Future<List<RoutingCapabilities>> getRoutingCapabilities(String owner) async {
    final data = await _read(owner, ApiConstants.routingCapabilities) as List;
    return List.unmodifiable(
      data
          .map(
            (item) =>
                RoutingCapabilitiesModel.fromJson(item as Map<String, dynamic>),
          )
          .whereType<RoutingCapabilities>(),
    );
  }

  Future<TransportationMode?> updateBookmarkTransportation(
    String owner,
    String id,
    TransportationMode? mode,
  ) async {
    final response = await _api.patch<Map<String, dynamic>>(
      ApiConstants.savedPlace(id),
      data: TransportationPreferenceModel.locationPatch(mode),
      options: _bound(owner),
    );
    final data = _payload(response) as Map<String, dynamic>;
    return TransportationPreferenceModel.modeFromJson(
      data['preferred_transportation_mode'],
    );
  }

  Future<void> clearDefault(String owner) async {
    await _api.delete(
      ApiConstants.defaultStartingLocation,
      options: _bound(owner),
    );
  }
}
