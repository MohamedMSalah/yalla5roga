class GroupInviteeLookupItem {
  const GroupInviteeLookupItem({
    required this.input,
    required this.phone,
    required this.valid,
    required this.isSelf,
    required this.registered,
    this.displayName,
  });

  final String input;
  final String? phone;
  final bool valid;
  final bool isSelf;
  final bool registered;
  final String? displayName;

  factory GroupInviteeLookupItem.fromJson(Map<String, dynamic> json) {
    return GroupInviteeLookupItem(
      input: json['input'] as String? ?? '',
      phone: json['phone'] as String?,
      valid: json['valid'] == true,
      isSelf: json['is_self'] == true,
      registered: json['registered'] == true,
    );
  }
}

class GroupInviteeLookupSummary {
  const GroupInviteeLookupSummary({
    required this.appDownloadUrl,
    required this.total,
    required this.registered,
    required this.unregistered,
    required this.excludedSelf,
    required this.invalid,
    required this.results,
  });

  final String appDownloadUrl;
  final int total;
  final int registered;
  final int unregistered;
  final int excludedSelf;
  final int invalid;
  final List<GroupInviteeLookupItem> results;

  factory GroupInviteeLookupSummary.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] is Map
        ? Map<String, dynamic>.from(json['summary'] as Map)
        : const <String, dynamic>{};
    final rawResults = json['results'] is List
        ? json['results'] as List
        : const <dynamic>[];
    return GroupInviteeLookupSummary(
      appDownloadUrl: json['app_download_url'] as String? ?? '',
      total: (summary['total'] as num?)?.toInt() ?? 0,
      registered: (summary['registered'] as num?)?.toInt() ?? 0,
      unregistered: (summary['unregistered'] as num?)?.toInt() ?? 0,
      excludedSelf: (summary['excluded_self'] as num?)?.toInt() ?? 0,
      invalid: (summary['invalid'] as num?)?.toInt() ?? 0,
      results: [
        for (final item in rawResults)
          if (item is Map)
            GroupInviteeLookupItem.fromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }
}
