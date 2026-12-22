import '../../../core/database/local_record.dart';
import '../../../core/network/api_gateway.dart';
import '../models/asset.dart';
import 'assets_api.dart';

Map<String, dynamic> assetJson(Asset a) => {
  'id': a.id,
  'assetCode': a.assetCode,
  'name': a.name,
  'category': a.category,
  'location': a.location,
  'description': a.description,
  'isActive': a.isActive,
  if (a.cachedAt != null) 'cachedAt': a.cachedAt!.toUtc().toIso8601String(),
};

class CachedAssetsApi extends AssetsApi {
  CachedAssetsApi(this.remote, this.store);
  final AssetsApi remote;
  final InspectionStore store;
  bool usingCache = false;
  Future<void> _keep(Asset asset) => store.cache('assets', asset.id, {
    ...assetJson(asset),
    'cachedAt': DateTime.now().toUtc().toIso8601String(),
  });
  bool _offline(Object error) =>
      error is ApiFailure && (error.status == null || error.status == 503);
  @override
  Future<AssetPage> list({
    String search = '',
    String category = '',
    String status = 'active',
    int page = 1,
  }) async {
    try {
      final result = await remote.list(
        search: search,
        category: category,
        status: status,
        page: page,
      );
      for (final a in result.assets) {
        await _keep(a);
      }
      usingCache = false;
      return result;
    } catch (e) {
      if (!_offline(e)) rethrow;
      final rows =
          (await store.cached('assets'))
              .map(Asset.fromJson)
              .where(
                (a) =>
                    a.isActive &&
                    (category.isEmpty || a.category == category) &&
                    '${a.assetCode} ${a.name} ${a.category} ${a.location}'
                        .toLowerCase()
                        .contains(search.toLowerCase()),
              )
              .toList()
            ..sort((a, b) => a.assetCode.compareTo(b.assetCode));
      usingCache = true;
      return AssetPage(
        assets: rows.skip((page - 1) * 20).take(20).toList(),
        total: rows.length,
        hasMore: page * 20 < rows.length,
        categories: rows.map((a) => a.category).toSet().toList(),
      );
    }
  }

  Future<Asset> _lookup(
    Future<Asset> Function() request,
    bool Function(Asset) matches,
  ) async {
    try {
      final a = await request();
      await _keep(a);
      usingCache = false;
      return a;
    } catch (e) {
      if (!_offline(e)) rethrow;
      final a = (await store.cached('assets'))
          .map(Asset.fromJson)
          .where((a) => a.isActive)
          .where(matches)
          .firstOrNull;
      if (a == null) {
        throw const ApiFailure(
          'This asset was not cached. Connect for an online lookup.',
        );
      }
      usingCache = true;
      return a;
    }
  }

  @override
  Future<Asset> detail(String id) =>
      _lookup(() => remote.detail(id), (a) => a.id == id);
  @override
  Future<Asset> byCode(String code) =>
      _lookup(() => remote.byCode(code), (a) => a.assetCode == code);
  @override
  Future<Asset> create(Map<String, dynamic> body) => remote.create(body);
  @override
  Future<Asset> update(String id, Map<String, dynamic> body) =>
      remote.update(id, body);
  @override
  Future<Asset> deactivate(String id) => remote.deactivate(id);
}
