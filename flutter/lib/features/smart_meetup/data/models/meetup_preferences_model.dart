import '../../domain/entities/meetup_preferences.dart';

abstract final class MeetupPreferencesModel {
  static MeetupPreferences fromJson(Map<String, dynamic> json) {
    final time = json['plannedMeetupAt'] as String?;
    return MeetupPreferences(
      countryId: json['countryId'] as String?,
      governorateIds: _ids(json['governorateIds']),
      cityIds: _ids(json['cityIds']),
      categoryIds: Set.unmodifiable(
        (json['categoryIds'] as List).cast<String>(),
      ),
      budgetLevels: Set.unmodifiable(
        (json['budgetLevels'] as List).map(
          (value) => _parse(BudgetLevel.values, value),
        ),
      ),
      minimumRating: (json['minimumRating'] as num?)?.toDouble(),
      additionalPriorities: Set.unmodifiable(
        (json['additionalPriorities'] as List)
            .where((value) => value != 'SHORTEST_DISTANCE')
            .map((value) => _parse(OptimizationPriority.values, value)),
      ),
      plannedMeetupAt: time == null ? null : DateTime.parse(time),
      requireOpenAtMeetupTime: json['requireOpenAtMeetupTime'] as bool,
      optimization: json['optimization'] == null
          ? MeetupOptimization.balanced
          : _parse(
              MeetupOptimization.values,
              json['optimization'] == 'SHORTEST_TOTAL_TIME'
                  ? 'SHORTEST_DISTANCE'
                  : json['optimization'],
            ),
    );
  }

  static Map<String, dynamic> toJson(MeetupPreferences preferences) => {
    'countryId': ?preferences.countryId,
    'governorateIds': preferences.governorateIds.toList(),
    if (preferences.governorateIds.isEmpty)
      'cityIds': preferences.cityIds.toList(),
    'categoryIds': preferences.categoryIds.toList(),
    'budgetLevels': preferences.budgetLevels.map(enumToApi).toList(),
    'minimumRating': preferences.minimumRating,
    'additionalPriorities': preferences.additionalPriorities
        .map(enumToApi)
        .toList(),
    'plannedMeetupAt': preferences.plannedMeetupAt?.toUtc().toIso8601String(),
    'requireOpenAtMeetupTime': preferences.requireOpenAtMeetupTime,
    'optimization': enumToApi(preferences.optimization),
  };

  static MeetupFilterOptions readOptions(Map<String, dynamic> json) =>
      MeetupFilterOptions(
        defaultCountryId:
            (json['defaults'] as Map<String, dynamic>?)?['countryId']
                as String? ??
            _options(json['countries'])
                    .where((country) => country['iso2'] == 'EG')
                    .firstOrNull?['id']
                as String?,
        countries: List.unmodifiable([
          for (final country in _options(json['countries']))
            MeetupCountryOption(
              country['id'] as String,
              country['name_en'] as String,
              country['name_ar'] as String,
            ),
        ]),
        governorates: List.unmodifiable([
          for (final governorate in _options(json['governorates']))
            MeetupGovernorateOption(
              governorate['id'] as String,
              governorate['name_en'] as String,
              governorate['name_ar'] as String,
              countryId: governorate['country_id'] as String,
              administrativeCode: governorate['administrative_code'] as String?,
            ),
        ]),
        areas: List.unmodifiable([
          for (final area in _options(json['areas']))
            MeetupAreaOption(
              area['id'] as String,
              area['name_en'] as String,
              area['name_ar'] as String,
              governorateId: area['governorate_id'] as String,
            ),
        ]),
        optimizations: json['optimizations'] == null
            ? MeetupOptimization.values
            : List.unmodifiable(
                (json['optimizations'] as List)
                    .where((value) => value != 'SHORTEST_TOTAL_TIME')
                    .map((value) => _parse(MeetupOptimization.values, value)),
              ),
        categories: List.unmodifiable(
          (json['categories'] as List).map((item) {
            final category = item as Map<String, dynamic>;
            return MeetupCategoryOption(
              category['id'] as String,
              category['name_en'] as String,
              category['name_ar'] as String,
            );
          }),
        ),
        cities: List.unmodifiable(
          (json['cities'] as List? ?? const []).map((item) {
            final city = item as Map<String, dynamic>;
            return MeetupCityOption(
              city['id'] as String,
              city['name_en'] as String,
              city['name_ar'] as String,
            );
          }),
        ),
      );

  static Set<String> _ids(Object? value) =>
      Set.unmodifiable((value as List? ?? const []).cast<String>());

  static Iterable<Map<String, dynamic>> _options(Object? value) =>
      (value as List? ?? const []).cast<Map<String, dynamic>>();

  static String enumToApi(Enum value) => value.name
      .replaceAllMapped(RegExp(r'[A-Z]'), (match) => '_${match[0]}')
      .toUpperCase();

  static T _parse<T extends Enum>(List<T> values, Object? raw) =>
      values.firstWhere((value) => enumToApi(value) == raw);
}
