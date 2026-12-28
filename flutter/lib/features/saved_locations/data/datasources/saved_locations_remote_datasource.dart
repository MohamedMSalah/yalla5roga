import 'package:dio/dio.dart';
import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';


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
    final locations = List<SavedLocation>.unmodifiable(
      (data['locations'] as List).map(
        (item) => SavedLocationModel.fromJson(item as Map<String, dynamic>),
      ),
    );
    return (
      locations: locations,
      defaultLocation: _readDefault(data) ?? soleServerDefault(locations),
    );
  }

  // Only reconstruct a missing projection from an authoritative server flag.
  // Do not promote offline drafts or infer consent from an account default.
  static DefaultStartingLocation? soleServerDefault(List<SavedLocation> rows) =>
      rows.length == 1 && rows.single.isDefault
      ? DefaultStartingLocation.personal(rows.single)
      : null;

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

  Future<void> clearDefault(String owner) async {
    await _api.delete(
      ApiConstants.defaultStartingLocation,
      options: _bound(owner),
    );
  }
}
