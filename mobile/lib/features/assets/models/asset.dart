class Asset {
  const Asset({
    required this.id,
    required this.assetCode,
    required this.name,
    required this.category,
    required this.location,
    required this.isActive,
    this.description,
    this.cachedAt,
  });
  final String id, assetCode, name, category, location;
  final String? description;
  final bool isActive;
  final DateTime? cachedAt;
  factory Asset.fromJson(Map<String, dynamic> json) {
    if ([
          'id',
          'assetCode',
          'name',
          'category',
          'location',
        ].any((key) => json[key] is! String) ||
        json['isActive'] is! bool) {
      throw const FormatException('Invalid asset response.');
    }
    return Asset(
      id: json['id'] as String,
      assetCode: json['assetCode'] as String,
      name: json['name'] as String,
      category: json['category'] as String,
      location: json['location'] as String,
      isActive: json['isActive'] as bool,
      description: json['description'] as String?,
      cachedAt: DateTime.tryParse(json['cachedAt'] as String? ?? ''),
    );
  }
}

class AssetPage {
  const AssetPage({
    required this.assets,
    required this.total,
    required this.hasMore,
    required this.categories,
    this.summary,
  });
  final List<Asset> assets;
  final int total;
  final bool hasMore;
  final List<String> categories;
  final Map<String, int>? summary;
  factory AssetPage.fromJson(Map<String, dynamic> json) {
    final pagination = json['pagination'] as Map<String, dynamic>;
    final filters = json['filters'] as Map<String, dynamic>;
    return AssetPage(
      assets: (json['data'] as List)
          .map((a) => Asset.fromJson(a as Map<String, dynamic>))
          .toList(),
      total: pagination['total'] as int,
      hasMore: pagination['hasNextPage'] as bool,
      categories: (filters['categories'] as List).cast<String>(),
      summary: json['summary'] == null
          ? null
          : (json['summary'] as Map<String, dynamic>).map(
              (key, value) => MapEntry(key, value as int),
            ),
    );
  }
}
