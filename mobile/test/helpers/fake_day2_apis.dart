import 'dart:async';

import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/features/auth/models/app_user.dart';
import 'package:assetcare/features/auth/services/auth_api.dart';
import 'package:assetcare/features/assets/models/asset.dart';
import 'package:assetcare/features/assets/services/assets_api.dart';

class FakeAuthApi extends AuthApi {
  FakeAuthApi({UserRole role = UserRole.technician})
    : profile = AppUser(
        id: 'test-user',
        name: 'Test User',
        email: 'test@example.invalid',
        role: role,
      );
  AppUser profile;
  ApiFailure? loginFailure, profileFailure;
  Completer<AuthResult>? pendingLogin;
  int loginCalls = 0;
  @override
  Future<AuthResult> login(String email, String password) async {
    loginCalls++;
    if (pendingLogin != null) return pendingLogin!.future;
    if (loginFailure != null) throw loginFailure!;
    return AuthResult('opaque-test-session', profile);
  }

  @override
  Future<Map<String, dynamic>> technician(
    String action,
    Map<String, dynamic> body,
  ) async => {
    'accessToken': 'opaque-test-session',
    'user': {
      'id': profile.id,
      'name': profile.name,
      'email': profile.email,
      'role': profile.roleLabel,
    },
  };
  @override
  Future<AppUser> me() async {
    if (profileFailure != null) throw profileFailure!;
    return profile;
  }
}

const testAsset = Asset(
  id: 'test-asset',
  assetCode: 'TEST-001',
  name: 'Device Alpha',
  category: 'Test equipment',
  location: 'Test room',
  isActive: true,
);

class FakeAssetsApi extends AssetsApi {
  List<Asset> items = [testAsset];
  String lastSearch = '';
  bool fail = false;
  int pageSize = 20;
  @override
  Future<AssetPage> list({
    String search = '',
    String category = '',
    String status = 'active',
    int page = 1,
  }) async {
    lastSearch = search;
    if (fail) throw const ApiFailure('Asset connection unavailable.');
    final selected = items
        .where(
          (a) =>
              (status == 'all' || a.isActive == (status == 'active')) &&
              (category.isEmpty || a.category == category) &&
              (search.isEmpty ||
                  '${a.assetCode} ${a.name} ${a.location}'
                      .toLowerCase()
                      .contains(search.toLowerCase())),
        )
        .toList();
    return AssetPage(
      assets: selected.skip((page - 1) * pageSize).take(pageSize).toList(),
      total: selected.length,
      hasMore: page * pageSize < selected.length,
      categories: items.map((a) => a.category).toSet().toList(),
      summary: {
        'totalAssets': items.length,
        'activeAssets': items.where((a) => a.isActive).length,
        'inactiveAssets': items.where((a) => !a.isActive).length,
      },
    );
  }

  @override
  Future<Asset> detail(String id) async => items.firstWhere((a) => a.id == id);
  @override
  Future<Asset> byCode(String code) async =>
      items.firstWhere((a) => a.assetCode == code);
  @override
  Future<Asset> create(Map<String, dynamic> body) async {
    final result = Asset.fromJson({
      'id': 'new-test-asset',
      'isActive': true,
      ...body,
    });
    items.add(result);
    return result;
  }

  @override
  Future<Asset> update(String id, Map<String, dynamic> body) async {
    final previous = await detail(id);
    final result = Asset.fromJson({
      'id': previous.id,
      'assetCode': previous.assetCode,
      'name': previous.name,
      'category': previous.category,
      'location': previous.location,
      'description': previous.description,
      'isActive': previous.isActive,
      ...body,
    });
    items = items.map((a) => a.id == id ? result : a).toList();
    return result;
  }

  @override
  Future<Asset> deactivate(String id) => update(id, {'isActive': false});
}
