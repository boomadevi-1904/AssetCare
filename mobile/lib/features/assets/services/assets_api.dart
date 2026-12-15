import '../../../core/network/api_gateway.dart';
import '../models/asset.dart';

abstract class AssetsApi {
  Future<AssetPage> list({
    String search = '',
    String category = '',
    String status = 'active',
    int page = 1,
  });
  Future<Asset> detail(String id);
  Future<Asset> byCode(String code);
  Future<Asset> create(Map<String, dynamic> body);
  Future<Asset> update(String id, Map<String, dynamic> body);
  Future<Asset> deactivate(String id);
}

class DioAssetsApi extends AssetsApi {
  DioAssetsApi(this.client);
  final ApiGateway client;
  Future<T> _parse<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiFailure {
      rethrow;
    } catch (_) {
      throw const ApiFailure('Unexpected asset response. Please retry.');
    }
  }

  @override
  Future<AssetPage> list({
    String search = '',
    String category = '',
    String status = 'active',
    int page = 1,
  }) => _parse(
    () async => AssetPage.fromJson(
      await client.request(
        '/api/assets',
        query: {
          'search': search,
          'category': category,
          'status': status,
          'page': page,
          'pageSize': 20,
        },
      ),
    ),
  );
  Future<Asset> _asset(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) => _parse(
    () async => Asset.fromJson(
      (await client.request(path, method: method, body: body))['asset']
          as Map<String, dynamic>,
    ),
  );
  @override
  Future<Asset> detail(String id) =>
      _asset('/api/assets/${Uri.encodeComponent(id)}');
  @override
  Future<Asset> byCode(String code) =>
      _asset('/api/assets/code/${Uri.encodeComponent(code)}');
  @override
  Future<Asset> create(Map<String, dynamic> body) =>
      _asset('/api/assets', method: 'POST', body: body);
  @override
  Future<Asset> update(String id, Map<String, dynamic> body) => _asset(
    '/api/assets/${Uri.encodeComponent(id)}',
    method: 'PATCH',
    body: body,
  );
  @override
  Future<Asset> deactivate(String id) =>
      _asset('/api/assets/${Uri.encodeComponent(id)}', method: 'DELETE');
}
