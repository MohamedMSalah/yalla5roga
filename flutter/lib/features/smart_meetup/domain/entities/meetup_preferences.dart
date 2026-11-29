enum BudgetLevel { affordable, moderate, expensive, unknown }

enum OptimizationPriority { topRated, budgetFriendly }

class MeetupPreferences {
  const MeetupPreferences({
    this.cityIds = const {},
    this.categoryIds = const {},
    this.budgetLevels = const {},
    this.minimumRating,
    this.additionalPriorities = const {},
    this.plannedMeetupAt,
    this.requireOpenAtMeetupTime = false,
  });

  static const selectableBudgets = [
    BudgetLevel.affordable,
    BudgetLevel.moderate,
    BudgetLevel.expensive,
  ];
  static const minimumRatings = <double?>[null, 3, 4, 4.5];
  final Set<String> cityIds;
  final Set<String> categoryIds;
  final Set<BudgetLevel> budgetLevels;
  final double? minimumRating;
  final Set<OptimizationPriority> additionalPriorities;
  final DateTime? plannedMeetupAt;
  final bool requireOpenAtMeetupTime;

  static const _unchanged = Object();

  MeetupPreferences copyWith({
    Set<String>? cityIds,
    Set<String>? categoryIds,
    Set<BudgetLevel>? budgetLevels,
    Object? minimumRating = _unchanged,
    Set<OptimizationPriority>? additionalPriorities,
  }) => MeetupPreferences(
    cityIds: cityIds ?? this.cityIds,
    categoryIds: categoryIds ?? this.categoryIds,
    budgetLevels: budgetLevels ?? this.budgetLevels,
    minimumRating: identical(minimumRating, _unchanged)
        ? this.minimumRating
        : minimumRating as double?,
    additionalPriorities: additionalPriorities ?? this.additionalPriorities,
    plannedMeetupAt: plannedMeetupAt,
    requireOpenAtMeetupTime: requireOpenAtMeetupTime,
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

class MeetupFilterOptions {
  const MeetupFilterOptions({required this.categories, required this.cities});

  final List<MeetupCategoryOption> categories;
  final List<MeetupCityOption> cities;

  bool supportsSelection(Set<String> ids) {
    final active = cities.map((city) => city.id).toSet();
    return ids.isNotEmpty && active.containsAll(ids);
  }
}
