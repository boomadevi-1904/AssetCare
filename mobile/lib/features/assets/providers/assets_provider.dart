import 'package:flutter/foundation.dart';

import '../../../core/network/api_gateway.dart';
import '../models/asset.dart';
import '../services/assets_api.dart';

class AssetsProvider extends ChangeNotifier {
  AssetsProvider(this.api, {required this.isAdmin})
    : status = isAdmin ? 'all' : 'active';
  final AssetsApi api;
  final bool isAdmin;
  List<Asset> assets = [];
  List<String> categories = [];
  Map<String, int>? summary;
  String search = '', category = '', status;
  String? error;
  bool loading = false, hasMore = false;
  int total = 0, _page = 0, _request = 0;
  bool _disposed = false;

  Future<void> load({bool more = false}) async {
    if (_disposed || (more && (loading || !hasMore))) return;
    final request = ++_request;
    final page = more ? _page + 1 : 1;
    loading = true;
    error = null;
    if (!more) {
      assets = [];
      summary = null;
    }
    notifyListeners();
    try {
      final result = await api.list(
        search: search,
        category: category,
        status: status,
        page: page,
      );
      if (_disposed || request != _request) return;
      assets = more ? [...assets, ...result.assets] : result.assets;
      categories = result.categories;
      summary = result.summary;
      total = result.total;
      hasMore = result.hasMore;
      _page = page;
    } catch (failure) {
      if (_disposed || request != _request) return;
      error = failure is ApiFailure
          ? failure.message
          : 'Could not load assets. Please retry.';
    }
    if (!_disposed && request == _request) {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() => load();
  Future<void> filter({String? search, String? category, String? status}) {
    this.search = search ?? this.search;
    this.category = category ?? this.category;
    this.status = status ?? this.status;
    return load();
  }

  Future<Asset> save(Map<String, dynamic> body, {String? id}) async {
    if (!isAdmin) {
      throw const ApiFailure('Administrator permission required.', status: 403);
    }
    final result = id == null
        ? await api.create(body)
        : await api.update(id, body);
    await refresh();
    return result;
  }

  Future<Asset> changeActive(Asset asset) async {
    if (!isAdmin) {
      throw const ApiFailure('Administrator permission required.', status: 403);
    }
    final result = asset.isActive
        ? await api.deactivate(asset.id)
        : await api.update(asset.id, {'isActive': true});
    await refresh();
    return result;
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    assets = [];
    summary = null;
    categories = [];
    super.dispose();
  }
}
