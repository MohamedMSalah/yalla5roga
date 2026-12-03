enum BudgetLevel { affordable, moderate, expensive, unknown }

enum OptimizationPriority { topRated, budgetFriendly }

enum MeetupOptimization {
  balanced,
  shortestTotalTime,
  shortestDistance,
  maximumFairness,
}

class MeetupPreferences {
  const MeetupPreferences({
    this.countryId,
    this.governorateIds = const {},
    this.cityIds = const {},
    this.categoryIds = const {},
    this.budgetLevels = const {},
    this.minimumRating,
    this.additionalPriorities = const {},
    this.plannedMeetupAt,
    this.requireOpenAtMeetupTime = false,
    this.optimization = MeetupOptimization.balanced,
  });

  static const selectableBudgets = [
    BudgetLevel.affordable,
    BudgetLevel.moderate,
    BudgetLevel.expensive,
  ];
  static const minimumRatings = <double?>[null, 3, 4, 4.5];
  final String? countryId;
  final Set<String> governorateIds;
  final Set<String> cityIds;
  final Set<String> categoryIds;
  final Set<BudgetLevel> budgetLevels;
  final double? minimumRating;
  final Set<OptimizationPriority> additionalPriorities;
  final DateTime? plannedMeetupAt;
  final bool requireOpenAtMeetupTime;
  final MeetupOptimization optimization;

  static const _unchanged = Object();

  MeetupPreferences copyWith({
    String? countryId,
    Set<String>? governorateIds,
    Set<String>? cityIds,
    Set<String>? categoryIds,
    Set<BudgetLevel>? budgetLevels,
    Object? minimumRating = _unchanged,
    Set<OptimizationPriority>? additionalPriorities,
    MeetupOptimization? optimization,
  }) => MeetupPreferences(
    countryId: countryId ?? this.countryId,
    governorateIds: governorateIds ?? this.governorateIds,
    cityIds: cityIds ?? this.cityIds,
    categoryIds: categoryIds ?? this.categoryIds,
    budgetLevels: budgetLevels ?? this.budgetLevels,
    minimumRating: identical(minimumRating, _unchanged)
        ? this.minimumRating
        : minimumRating as double?,
    additionalPriorities: additionalPriorities ?? this.additionalPriorities,
    plannedMeetupAt: plannedMeetupAt,
    requireOpenAtMeetupTime: requireOpenAtMeetupTime,
    optimization: optimization ?? this.optimization,
  );
}

class MeetupCategoryOption {
  const MeetupCategoryOption(this.id, this.nameEn, this.nameAr);

  final String id;
  final String nameEn;
  final String nameAr;

  String label(String languageCode) => languageCode == 'ar' ? nameAr : nameEn;
}

class MeetupCityOption {
  const MeetupCityOption(this.id, this.nameEn, this.nameAr);

  final String id;
  final String nameEn;
  final String nameAr;

  String label(String languageCode) => languageCode == 'ar' ? nameAr : nameEn;
}

class MeetupCountryOption extends MeetupCityOption {
  const MeetupCountryOption(super.id, super.nameEn, super.nameAr);
}

class MeetupGovernorateOption extends MeetupCityOption {
  const MeetupGovernorateOption(
    super.id,
    super.nameEn,
    super.nameAr, {
    required this.countryId,
    this.administrativeCode,
  });

  final String countryId;
  final String? administrativeCode;
}

class MeetupAreaOption extends MeetupCityOption {
  const MeetupAreaOption(
    super.id,
    super.nameEn,
    super.nameAr, {
    required this.governorateId,
  });

  final String governorateId;
}

class MeetupFilterOptions {
  const MeetupFilterOptions({
    required this.categories,
    this.cities = const [],
    this.countries = const [],
    this.governorates = const [],
    this.areas = const [],
    this.optimizations = MeetupOptimization.values,
    this.defaultCountryId,
  });

  final List<MeetupCategoryOption> categories;
  final List<MeetupCityOption> cities;
  final List<MeetupCountryOption> countries;
  final List<MeetupGovernorateOption> governorates;
  final List<MeetupAreaOption> areas;
  final List<MeetupOptimization> optimizations;
  final String? defaultCountryId;

  String? countryFor(MeetupPreferences preferences) =>
      preferences.countryId ??
      governorates
          .where((option) => isSelected(option, preferences))
          .firstOrNull
          ?.countryId ??
      defaultCountryId;

  Iterable<MeetupGovernorateOption> governoratesFor(
    MeetupPreferences preferences,
  ) {
    final country = countryFor(preferences);
    return governorates.where((option) => option.countryId == country);
  }

  bool isSelected(
    MeetupGovernorateOption option,
    MeetupPreferences preferences,
  ) =>
      preferences.governorateIds.contains(option.id) ||
      (preferences.governorateIds.isEmpty &&
          preferences.cityIds.contains(option.administrativeCode));

  Iterable<MeetupAreaOption> areasFor(MeetupPreferences preferences) {
    final regions = governoratesFor(preferences);
    final filtered =
        preferences.governorateIds.isNotEmpty || preferences.cityIds.isNotEmpty;
    final available = {
      for (final region in regions)
        if (!filtered || isSelected(region, preferences)) region.id,
    };
    return areas.where((option) => available.contains(option.governorateId));
  }

  Iterable<MeetupCityOption> selectedGeography(
    MeetupPreferences preferences,
    Set<String> areaIds,
  ) sync* {
    final country = countryFor(preferences);
    yield* countries.where((option) => option.id == country);
    yield* governoratesFor(preferences)
        .where((option) => isSelected(option, preferences));
    if (governorates.isEmpty) {
      yield* cities.where((option) => preferences.cityIds.contains(option.id));
    }
    yield* areasFor(preferences).where((option) => areaIds.contains(option.id));
  }

  bool supportsSelection(MeetupPreferences preferences) {
    if (countries.isEmpty) {
      return cities
          .map((city) => city.id)
          .toSet()
          .containsAll(preferences.cityIds);
    }
    final country = countryFor(preferences);
    if (!countries.any((option) => option.id == country)) return false;
    final regions = governoratesFor(preferences);
    return preferences.governorateIds.isEmpty
        ? regions
              .map((option) => option.administrativeCode)
              .toSet()
              .containsAll(preferences.cityIds)
        : regions
              .map((option) => option.id)
              .toSet()
              .containsAll(preferences.governorateIds);
  }
}
