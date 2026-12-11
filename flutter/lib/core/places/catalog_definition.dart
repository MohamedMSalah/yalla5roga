class CatalogDefinition {
  const CatalogDefinition({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.icon,
    this.group = '',
    this.mapPinAssetKey = '',
  });
  final String id, nameEn, nameAr, icon, group, mapPinAssetKey;
  factory CatalogDefinition.fromJson(Map<String, dynamic> json) =>
      CatalogDefinition(
        id: json['id'] as String,
        nameEn: (json['name_en'] ?? json['name'] ?? json['id']) as String,
        nameAr:
            (json['name_ar'] ?? json['name'] ?? json['name_en'] ?? json['id'])
                as String,
        icon: json['icon'] as String? ?? 'place',
        group: json['group_id'] as String? ?? '',
        mapPinAssetKey: json['map_pin_asset_key'] as String? ?? '',
      );
  String label(String language) => language == 'ar' ? nameAr : nameEn;
}
